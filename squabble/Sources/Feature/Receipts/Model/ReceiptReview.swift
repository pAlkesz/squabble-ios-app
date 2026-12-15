import Foundation

/// The review page's receipt: what a reader returned, parsed into exact amounts the user can
/// fix before anything reaches the bill (docs/specs/receipt-scanning.md, "Adding up").
nonisolated struct ReceiptReview: Equatable {
    struct Row: Identifiable, Equatable, Sendable {
        let id: String
        var name: String
        /// Whole units; always 1 on an extra.
        var quantity: Int
        /// Its size; an extra's sign is `isDeduction`. Empty when the receipt's text couldn't be read.
        var amount: AmountExpression
        /// Nil on an item line.
        var kind: ReceiptScan.Extra.Kind?
        var isDeduction = false
        /// The reader's translations of the printed name; gone once the user renames it, since
        /// their words are then the name for everyone.
        var translations: [String: String] = [:]
        /// Nil on an extra, and on a line the phone's reader read.
        var category: ItemCategory?
        /// Unticked, it's crossed out and left off the bill: bought on the same receipt, but not
        /// for sharing.
        var isIncluded = true

        var isExtra: Bool { kind != nil }
    }

    /// Why "Done" can't go ahead, or what to say about the sum.
    enum Problem: Equatable {
        /// Rows whose amount couldn't be read, or nothing at all to split.
        case unreadable(Int)
        case nothingToSplit
        /// The rows add up to more than a bill may hold.
        case tooLarge
    }

    static let maxQuantity = 99

    let currencyCode: String
    let title: String?
    /// The receipt's language, when the reader said.
    let language: String?
    private(set) var lines: [Row]
    private(set) var extras: [Row]
    /// Empty when no total was read: the rows' sum stands in.
    private(set) var total: AmountExpression
    private let original: [Row]

    /// `currencies` are those a bill may be in; a receipt in any other is read as `fallbackCurrency`.
    init(scan: ReceiptScan, fallbackCurrency: String, currencies: Set<String>, appLanguage: String = AppLanguage.current, makeID: () -> String = { UUID().uuidString }) {
        let code = scan.currency.map { $0.uppercased() }.flatMap { currencies.contains($0) ? $0 : nil } ?? fallbackCurrency
        let digits = CurrencyPrecision.fractionDigits(for: code)
        func expression(_ text: String) -> AmountExpression {
            guard let value = ReceiptAmount.parse(text, fractionDigits: digits) else { return AmountExpression(fractionDigits: digits) }
            return AmountExpression(value: abs(value), fractionDigits: digits)
        }
        // A row's amount that couldn't be read is 0, never blank: the gap to the total says
        // something's missing, and there's nothing to fill in before going on.
        func rowAmount(_ text: String) -> AmountExpression {
            let read = expression(text)
            return read.isEmpty ? AmountExpression(value: 0, fractionDigits: digits) : read
        }
        currencyCode = code
        language = scan.language
        title = [scan.merchant, scan.place?[appLanguage]]
            .compactMap { $0.map(Self.cleaned) }
            .first { !$0.isEmpty }
            .map { String($0.prefix(Bill.maxTitleLength)) }
        lines = scan.lines.map { line in
            Row(
                id: makeID(),
                name: Self.cleaned(line.name),
                quantity: min(max(line.quantity, 1), Self.maxQuantity),
                amount: rowAmount(line.amount),
                translations: Self.cleaned(line.translations),
                category: line.category.map { ItemCategory(rawValue: $0) ?? .other }
            )
        }
        extras = scan.extras.map { extra in
            let value = ReceiptAmount.parse(extra.amount, fractionDigits: digits)
            return Row(
                id: makeID(),
                name: Self.cleaned(extra.label),
                quantity: 1,
                amount: rowAmount(extra.amount),
                kind: extra.kind,
                // A discount comes off whether or not it's printed with a minus.
                isDeduction: (value.map { $0 < 0 } ?? false) || extra.kind == .discount,
                translations: Self.cleaned(extra.translations)
            )
        }
        total = scan.total.map(expression) ?? AmountExpression(fractionDigits: digits)
        original = lines + extras
    }

    private var fractionDigits: Int { CurrencyPrecision.fractionDigits(for: currencyCode) }

    // MARK: - Editing

    mutating func setName(_ name: String, of id: String) {
        update(id) {
            $0.name = String(name.prefix(BillItem.maxNameLength))
            $0.translations = [:]
        }
    }

    // MARK: - Translation

    /// Whether there's a translation into `appLanguage` to switch to.
    func isTranslatable(into appLanguage: String) -> Bool {
        language != appLanguage && rows.contains { $0.translations[appLanguage] != nil }
    }

    /// The row's name as shown: its translation into `appLanguage` when `translated`.
    func shownName(of row: Row, in appLanguage: String, translated: Bool) -> String {
        translated ? row.translations[appLanguage] ?? row.name : row.name
    }

    mutating func setQuantity(_ quantity: Int, of id: String) {
        update(id) { $0.quantity = min(max(quantity, 1), Self.maxQuantity) }
    }

    mutating func press(_ key: AmountExpression.Key, on id: String) {
        update(id) { $0.amount.press(key) }
    }

    mutating func pressTotal(_ key: AmountExpression.Key) {
        total.press(key)
    }

    /// The pad has moved on from a row: a sum is worked out, and anything that isn't an amount
    /// (left blank, or a sum that can't be worked out) is 0.
    mutating func settleAmount(of id: String) {
        update(id) { row in
            if row.amount.hasOperator { row.amount.press(.equals) }
            if row.amount.value == nil { row.amount = AmountExpression(value: 0, fractionDigits: row.amount.fractionDigits) }
        }
    }

    /// The name field has lost focus. A blank isn't a name: a line that was named gets its name
    /// back (translations included), a new line with nothing on it goes, as in Reminders, and
    /// one with an amount is "Item 3".
    mutating func settleName(of id: String, before: Row?) {
        guard let index = lines.firstIndex(where: { $0.id == id }) ?? extras.firstIndex(where: { $0.id == id }) else { return }
        let isLine = lines.contains { $0.id == id }
        let row = isLine ? lines[index] : extras[index]
        guard row.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let before, !before.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            update(id) {
                $0.name = before.name
                $0.translations = before.translations
            }
        } else if (minorUnits(of: row) ?? 0) == 0 {
            remove(id)
        } else {
            let name = isLine
                ? String(localized: "Item \(index + 1)", comment: "Receipt review: the name a line gets when it's left blank.")
                : String(localized: "Extra \(index + 1)", comment: "Receipt review: the name an extra gets when it's left blank.")
            update(id) { $0.name = name }
        }
    }

    func row(_ id: String) -> Row? {
        (lines + extras).first { $0.id == id }
    }

    mutating func toggleIncluded(of id: String) {
        update(id) { $0.isIncluded.toggle() }
    }

    mutating func toggleDeduction(of id: String) {
        update(id) { $0.isDeduction.toggle() }
    }

    mutating func remove(_ id: String) {
        lines.removeAll { $0.id == id }
        extras.removeAll { $0.id == id }
    }

    /// An empty item line at the end; returns its id.
    @discardableResult
    mutating func addLine(id: String = UUID().uuidString) -> String {
        lines.append(Row(id: id, name: "", quantity: 1, amount: AmountExpression(value: 0, fractionDigits: fractionDigits)))
        return id
    }

    private mutating func update(_ id: String, _ change: (inout Row) -> Void) {
        if let index = lines.firstIndex(where: { $0.id == id }) {
            change(&lines[index])
        } else if let index = extras.firstIndex(where: { $0.id == id }) {
            change(&extras[index])
        }
    }

    // MARK: - Reading

    /// A row's amount in minor units, signed; nil while it can't be read.
    func minorUnits(of row: Row) -> Int64? {
        guard let value = row.amount.value, let money = Money(rounding: value, currencyCode: currencyCode) else { return nil }
        return row.isDeduction ? -money.minorUnits : money.minorUnits
    }

    private var rows: [Row] { lines + extras }

    var unreadableCount: Int {
        rows.count { minorUnits(of: $0) == nil }
    }

    /// Every row added up, ticked or not, to check the reading against the printed total; nil
    /// while one can't be read.
    var sum: Money? {
        Self.sum(of: rows, in: currencyCode, minorUnits: minorUnits)
    }

    /// The unticked rows added up, zero with none.
    private var leftOutSum: Money? {
        Self.sum(of: rows.filter { !$0.isIncluded }, in: currencyCode, minorUnits: minorUnits)
    }

    var leftOutCount: Int { rows.count { !$0.isIncluded } }

    private static func sum(of rows: [Row], in currencyCode: String, minorUnits: (Row) -> Int64?) -> Money? {
        var minor: Int64 = 0
        for row in rows {
            guard let units = minorUnits(row) else { return nil }
            let (added, overflow) = minor.addingReportingOverflow(units)
            guard !overflow else { return nil }
            minor = added
        }
        return Money(minorUnits: minor, currencyCode: currencyCode)
    }

    /// The total as read or typed; nil when there isn't one.
    var readTotal: Money? {
        total.value.flatMap { Money(rounding: $0, currencyCode: currencyCode) }
    }

    /// The bill's total: the receipt's, or the rows' sum without one, less the unticked rows.
    var billTotal: Money? {
        guard let whole = readTotal ?? sum, let leftOut = leftOutSum else { return nil }
        let (minor, overflow) = whole.minorUnits.subtractingReportingOverflow(leftOut.minorUnits)
        return overflow ? nil : Money(minorUnits: minor, currencyCode: currencyCode)
    }

    /// The total minus the rows: positive means the rows come to less. Nil without a read
    /// total or while a row can't be read.
    var difference: Money? {
        guard let readTotal, let sum else { return nil }
        return Money(minorUnits: readTotal.minorUnits - sum.minorUnits, currencyCode: currencyCode)
    }

    var addsUp: Bool { difference?.minorUnits == 0 }

    var problem: Problem? {
        if unreadableCount > 0 { return .unreadable(unreadableCount) }
        guard lines.contains(where: \.isIncluded) else { return .nothingToSplit }
        guard let total = billTotal, total.minorUnits > 0 else { return .nothingToSplit }
        guard total.minorUnits <= Bill.maxTotalMinor, unitCount <= BillItem.maxCount else { return .tooLarge }
        return nil
    }

    private var unitCount: Int { lines.filter(\.isIncluded).reduce(0) { $0 + $1.quantity } }

    /// Rows the user changed, added or removed since the reader's version, for the testing
    /// phase's numbers.
    var editedRowCount: Int {
        let originals = Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
        let current = Set(rows.map(\.id))
        let changed = rows.count { originals[$0.id] != $0 }
        let removed = original.count { !current.contains($0.id) }
        return changed + removed
    }

    var lineCount: Int { lines.count }

    /// One bill item per unit: "3 × Beer" for 4 470 is three beers of 1 490, their line's
    /// amount shared by the leftover cents rule. Extras aren't items: they're what the total
    /// has beyond them, which the split spreads like a tip.
    func makeReceipt(makeID: () -> String = { UUID().uuidString }) -> ScannedReceipt? {
        guard problem == nil, let total = billTotal else { return nil }
        var items: [BillItem] = []
        for line in lines where line.isIncluded {
            guard let units = minorUnits(of: line) else { return nil }
            let name = Self.cleaned(line.name).isEmpty ? String(localized: "Mystery item", comment: "Receipt review: the name of a line left without one.") : Self.cleaned(line.name)
            guard line.quantity > 1 else {
                items.append(BillItem(id: makeID(), name: name, amountMinor: units, sharedBy: [], translations: line.translations, language: language(of: line), category: line.category))
                continue
            }
            let ids = (0..<line.quantity).map { _ in makeID() }
            guard let amounts = try? BillSplit.equally(units, among: ids) else { return nil }
            items += ids.map {
                BillItem(id: $0, name: name, amountMinor: amounts[$0] ?? 0, sharedBy: [], line: line.id, translations: line.translations, language: language(of: line), category: line.category)
            }
        }
        return ScannedReceipt(title: title, total: total, items: items)
    }

    /// The receipt's language, on items that came translated.
    private func language(of row: Row) -> String? {
        row.translations.isEmpty ? nil : language
    }

    private static func cleaned(_ translations: [String: String]?) -> [String: String] {
        (translations ?? [:]).mapValues(cleaned).filter { !$0.value.isEmpty }
    }

    private static func cleaned(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(BillItem.maxNameLength))
    }
}
