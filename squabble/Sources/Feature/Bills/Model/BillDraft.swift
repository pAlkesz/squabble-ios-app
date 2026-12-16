import Foundation

/// Everything on the bill form, for a new bill or an edit: the amount and what it was for on
/// the first page, then who paid and how it's split on the second.
nonisolated struct BillDraft: Identifiable, Equatable {
    /// The split page's tabs.
    enum Mode: CaseIterable, Sendable {
        /// Equal among those ticked, unless someone's amount is typed in; the rest is shared
        /// equally among the others.
        case amount
        /// Percentages, typed or the rest of 100% shared equally.
        case percent
        /// Whole shares, one each until changed.
        case shares
        /// Each item among whoever had it; only offered on a bill with items (a scanned receipt).
        case items
    }

    /// Why the split can't be saved yet, for the line above the button.
    enum Problem: Error, Equatable {
        case noTotal
        case nobody
        /// The total minus what's assigned; negative is too much.
        case amountsOff(Money)
        /// 100% minus what's assigned, in hundredths of a percent.
        case percentOff(Int64)
        case noShares
        /// Items nobody has claimed yet.
        case unclaimedItems(Int)
    }

    let id: String
    /// Who can pay and share: the current members, and on an edit anyone already on the bill.
    let candidates: [String]
    private let original: Bill?
    /// The day of a bill being edited; a new one is dated the day it's saved.
    private let date: CalendarDay
    private(set) var currencyCode: String
    private(set) var amount: AmountExpression
    private(set) var title = ""
    var paidBy: String
    private(set) var mode: Mode = .amount
    private(set) var included: Set<String>
    private(set) var fixedAmounts: [String: AmountExpression] = [:]
    private(set) var fixedPercents: [String: AmountExpression] = [:]
    /// Missing means one share.
    private(set) var shareCounts: [String: AmountExpression] = [:]
    /// From a scanned receipt, or a bill that was split by item.
    private(set) var items: [BillItem] = []

    init(newBillIn group: SquabbleGroup, by uid: String, id: String = UUID().uuidString) {
        self.id = id
        currencyCode = group.currencyCode
        amount = AmountExpression(fractionDigits: CurrencyPrecision.fractionDigits(for: group.currencyCode))
        candidates = group.currentMembers.map(\.id)
        original = nil
        date = CalendarDay(.now)
        paidBy = uid
        included = Set(candidates)
    }

    init(editing bill: Bill, in group: SquabbleGroup) {
        id = bill.id
        currencyCode = bill.currencyCode
        let digits = CurrencyPrecision.fractionDigits(for: bill.currencyCode)
        amount = AmountExpression(value: bill.total.amount, fractionDigits: digits)
        let current = group.currentMembers.map(\.id)
        let former = Set(bill.shares.keys).union([bill.paidBy]).subtracting(current)
        candidates = current + former.sorted()
        original = bill
        date = bill.date
        title = bill.title
        paidBy = bill.paidBy
        included = Set(bill.shares.keys)
        switch (bill.split, bill.weights) {
        case (.equally, _):
            break
        case (.percent, let weights?):
            mode = .percent
            included = Set(weights.keys)
            fixedPercents = weights.mapValues { AmountExpression(value: Decimal($0) / 100, fractionDigits: 2) }
        case (.shares, let weights?):
            mode = .shares
            included = Set(weights.keys)
            shareCounts = weights.mapValues { AmountExpression(value: Decimal($0), fractionDigits: 0) }
        case (.byItem, _) where !bill.items.isEmpty:
            mode = .items
            items = bill.items
        default:
            // Exact amounts, or a split from a newer version: its shares, as typed amounts.
            fixedAmounts = bill.shares.mapValues {
                AmountExpression(value: Money(minorUnits: $0, currencyCode: bill.currencyCode).amount, fractionDigits: digits)
            }
        }
    }

    var isNew: Bool { original == nil }

    /// The split page's tabs: Items only on a bill that has some.
    var modes: [Mode] {
        Mode.allCases.filter { $0 != .items || !items.isEmpty }
    }

    private var fractionDigits: Int { CurrencyPrecision.fractionDigits(for: currencyCode) }

    // MARK: - Editing

    mutating func pressAmount(_ key: AmountExpression.Key) {
        amount.press(key)
    }

    mutating func setTitle(_ input: String) {
        title = String(input.prefix(Bill.maxTitleLength))
    }

    /// Amounts already typed are kept, rounded to the new currency's precision.
    mutating func setCurrency(_ code: String) {
        guard code != currencyCode else { return }
        currencyCode = code
        let digits = fractionDigits
        func redo(_ expression: AmountExpression) -> AmountExpression {
            expression.value.map { AmountExpression(value: $0, fractionDigits: digits) } ?? AmountExpression(fractionDigits: digits)
        }
        amount = amount.isEmpty ? AmountExpression(fractionDigits: digits) : redo(amount)
        fixedAmounts = fixedAmounts.mapValues(redo)
    }

    mutating func setMode(_ mode: Mode) {
        guard modes.contains(mode) else { return }
        self.mode = mode
    }

    /// A read receipt: its total, a title if there isn't one yet, its currency, and its items,
    /// split by item with nobody claiming anything yet.
    mutating func apply(_ receipt: ScannedReceipt) {
        if receipt.total.currencyCode != currencyCode { setCurrency(receipt.total.currencyCode) }
        amount = AmountExpression(value: receipt.total.amount, fractionDigits: fractionDigits)
        if validTitle == nil, let title = receipt.title { setTitle(title) }
        items = receipt.items
        mode = items.isEmpty ? .amount : .items
    }

    /// Ticks or unticks someone on an item.
    mutating func toggle(_ uid: String, onItem itemID: String) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        if items[index].sharedBy.contains(uid) {
            items[index].sharedBy.remove(uid)
        } else {
            items[index].sharedBy.insert(uid)
        }
    }

    /// Puts all of `people` on an item, or takes them all off when they're all on it already.
    mutating func toggleEveryone(_ people: [String], onItem itemID: String) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].sharedBy = items[index].sharedBy.isSuperset(of: people) ? [] : Set(people)
    }

    /// How many items have nobody on them.
    var unclaimedItemCount: Int {
        items.count { $0.sharedBy.isEmpty }
    }

    mutating func toggle(_ uid: String) {
        if included.contains(uid) {
            included.remove(uid)
        } else {
            included.insert(uid)
        }
        // A typed value belongs to someone who's in.
        fixedAmounts[uid] = nil
        fixedPercents[uid] = nil
    }

    /// Ticks everyone, or nobody when everyone already is.
    mutating func toggleEveryone() {
        included = includesEveryone ? [] : Set(candidates)
        fixedAmounts = [:]
        fixedPercents = [:]
    }

    /// A key pressed on someone's value in the current tab. Typing starts from nothing, not
    /// from the value shown, as a calculator does.
    mutating func press(_ key: AmountExpression.Key, for uid: String) {
        included.insert(uid)
        switch mode {
        case .amount:
            var expression = fixedAmounts[uid] ?? AmountExpression(fractionDigits: fractionDigits)
            expression.press(key)
            fixedAmounts[uid] = expression.isEmpty ? nil : expression
        case .percent:
            var expression = fixedPercents[uid] ?? AmountExpression(fractionDigits: 2)
            expression.press(key)
            fixedPercents[uid] = expression.isEmpty ? nil : expression
        case .shares:
            var expression = shareCounts[uid] ?? AmountExpression(fractionDigits: 0)
            expression.press(key)
            shareCounts[uid] = expression.isEmpty ? nil : expression
        case .items:
            break
        }
    }

    /// Whether someone's value in the current tab was typed rather than worked out.
    func isTyped(_ uid: String) -> Bool {
        switch mode {
        case .amount: fixedAmounts[uid] != nil
        case .percent: fixedPercents[uid] != nil
        case .shares: shareCounts[uid] != nil
        case .items: false
        }
    }

    func typed(_ uid: String) -> AmountExpression? {
        switch mode {
        case .amount: fixedAmounts[uid]
        case .percent: fixedPercents[uid]
        case .shares: shareCounts[uid]
        case .items: nil
        }
    }

    /// Anything changed from splitting equally among everyone, or, by item, from nobody
    /// having claimed anything.
    var isCustomized: Bool {
        if mode == .items { return items.contains { !$0.sharedBy.isEmpty } }
        return mode != .amount || !includesEveryone || !fixedAmounts.isEmpty || !fixedPercents.isEmpty || !shareCounts.isEmpty
    }

    mutating func reset() {
        if mode == .items {
            for index in items.indices { items[index].sharedBy = [] }
            return
        }
        mode = .amount
        included = Set(candidates)
        fixedAmounts = [:]
        fixedPercents = [:]
        shareCounts = [:]
    }

    // MARK: - Reading

    /// Nil until there's an amount the server would take.
    var total: Money? {
        guard let value = amount.value, let money = Money(amount: value, currencyCode: currencyCode),
              money.minorUnits > 0, money.minorUnits <= Bill.maxTotalMinor else { return nil }
        return money
    }

    var validTitle: String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var includesEveryone: Bool { included.isSuperset(of: candidates) }

    /// Those ticked, in the members' order; by item, everyone who can claim an item.
    private var people: [String] { mode == .items ? candidates : candidates.filter(included.contains) }

    /// The shares, or nil while the split doesn't work out (see `problem`).
    var shares: [String: Int64]? {
        try? result().get()
    }

    var problem: Problem? {
        if case .failure(let problem) = result() { return problem }
        return nil
    }

    /// Each person's percentage in the percent tab, in hundredths: typed, or the rest of 100%
    /// shared equally among the others.
    var percents: [String: Int64]? {
        let typed = people.filter { fixedPercents[$0] != nil }
        let others = BillSplit.rotated(people.filter { fixedPercents[$0] == nil }, by: id)
        var result: [String: Int64] = [:]
        for uid in typed {
            guard let value = fixedPercents[uid]?.value else { return nil }
            result[uid] = Self.scaled(value, digits: 2)
        }
        let rest = Self.whole - result.values.reduce(0, +)
        if !others.isEmpty, rest >= 0, let split = try? BillSplit.equally(rest, among: others) {
            result.merge(split) { $1 }
        }
        return result
    }

    /// What saving would do to someone's balance.
    func effect(on uid: String) -> Money? {
        guard let total, let shares else { return nil }
        return Money(minorUnits: (paidBy == uid ? total.minorUnits : 0) - (shares[uid] ?? 0), currencyCode: currencyCode)
    }

    var canContinue: Bool { total != nil && validTitle != nil }

    var canSave: Bool { makeBill(by: "") != nil }

    func makeBill(by uid: String) -> Bill? {
        guard let total, let title = validTitle, let shares else { return nil }
        return Bill(
            id: id,
            title: title,
            date: isNew ? CalendarDay(.now) : date,
            currencyCode: currencyCode,
            totalMinor: total.minorUnits,
            paidBy: paidBy,
            split: split,
            weights: weights,
            items: mode == .items ? items : [],
            shares: shares,
            createdBy: original?.createdBy ?? uid,
            createdAt: original?.createdAt,
            updatedBy: uid
        )
    }

    /// A new itemized bill can go out for everyone to claim their own items instead
    /// (docs/specs/claiming.md).
    var canPostOpen: Bool { isNew && mode == .items && makeOpenBill(by: "") != nil }

    /// What everyone comes to with the items as they're ticked now, an unticked one on the payer.
    var claimingShares: [String: Int64]? {
        guard let total else { return nil }
        let claims = BillClaims.claims(from: items)
        let bare = items.map { item in
            var item = item
            item.sharedBy = []
            return item
        }
        return BillClaims.shares(billID: id, totalMinor: total.minorUnits, items: bare, claims: claims, paidBy: paidBy)
    }

    /// The bill as an open one: whatever's ticked goes in as claims, the rest is left to claim.
    func makeOpenBill(by uid: String) -> Bill? {
        guard isNew, mode == .items, !items.isEmpty, let total, let title = validTitle, let shares = claimingShares else { return nil }
        return Bill(
            id: id,
            title: title,
            date: CalendarDay(.now),
            currencyCode: currencyCode,
            totalMinor: total.minorUnits,
            paidBy: paidBy,
            split: .byItem,
            items: items.map { item in
                var item = item
                item.sharedBy = []
                return item
            },
            shares: shares,
            createdBy: uid,
            updatedBy: uid,
            isOpen: true,
            claims: BillClaims.claims(from: items)
        )
    }

    // MARK: - Splitting

    private var split: Bill.Split {
        switch mode {
        case .amount: people.contains { fixedAmounts[$0] != nil } ? .exactly : .equally
        case .percent: .percent
        case .shares: .shares
        case .items: .byItem
        }
    }

    private var weights: [String: Int64]? {
        switch mode {
        case .amount: nil
        case .percent: percents
        case .shares: counts
        case .items: nil
        }
    }

    private var counts: [String: Int64]? {
        var result: [String: Int64] = [:]
        for uid in people {
            guard let value = shareCounts[uid].map({ $0.value }) ?? 1 else { return nil }
            result[uid] = Self.scaled(value, digits: 0)
        }
        return result
    }

    private func result() -> Result<[String: Int64], Problem> {
        guard let total else { return .failure(.noTotal) }
        guard !people.isEmpty else { return .failure(.nobody) }
        switch mode {
        case .amount:
            var fixed: [String: Int64] = [:]
            for uid in people {
                guard let expression = fixedAmounts[uid] else { continue }
                guard let value = expression.value, let money = Money(amount: value, currencyCode: currencyCode) else {
                    return .failure(.amountsOff(total))
                }
                fixed[uid] = money.minorUnits
            }
            let others = BillSplit.rotated(people.filter { fixed[$0] == nil }, by: id)
            let rest = total.minorUnits - fixed.values.reduce(0, +)
            guard rest >= 0, !others.isEmpty || rest == 0 else {
                return .failure(.amountsOff(Money(minorUnits: rest, currencyCode: currencyCode)))
            }
            guard !others.isEmpty else { return .success(fixed) }
            guard let split = try? BillSplit.equally(rest, among: others) else { return .failure(.nobody) }
            return .success(fixed.merging(split) { $1 })
        case .percent:
            guard let percents else { return .failure(.percentOff(Self.whole)) }
            let assigned = percents.values.reduce(0, +)
            guard assigned == Self.whole else { return .failure(.percentOff(Self.whole - assigned)) }
            return proportional(total, percents)
        case .shares:
            guard let counts, counts.values.contains(where: { $0 > 0 }) else { return .failure(.noShares) }
            return proportional(total, counts)
        case .items:
            guard unclaimedItemCount == 0 else { return .failure(.unclaimedItems(unclaimedItemCount)) }
            let order = BillSplit.rotated(people, by: id)
            guard let shares = try? BillSplit.byItem(total.minorUnits, items: items, among: order) else {
                return .failure(.unclaimedItems(unclaimedItemCount))
            }
            return .success(shares.filter { $0.value != 0 })
        }
    }

    private func proportional(_ total: Money, _ weights: [String: Int64]) -> Result<[String: Int64], Problem> {
        let order = BillSplit.rotated(people, by: id)
        guard let shares = try? BillSplit.proportionally(total.minorUnits, weights: weights, among: order) else {
            return .failure(.noShares)
        }
        return .success(shares)
    }

    /// 100% in hundredths of a percent.
    static let whole: Int64 = 10_000

    /// A typed value in whole units of 10^-digits: 12.5% is 1250 hundredths. The pad already
    /// limits the decimals, so nothing is lost.
    private static func scaled(_ value: Decimal, digits: Int) -> Int64 {
        var shifted = value * pow(10, digits)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &shifted, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }
}
