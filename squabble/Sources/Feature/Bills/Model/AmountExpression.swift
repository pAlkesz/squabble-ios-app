import Foundation

/// What's typed on the calculator pad: a number, or a little sum like "12×44", worked out
/// exactly with `Decimal` and rounded once at the end to the field's precision.
nonisolated struct AmountExpression: Equatable, Sendable {
    enum Operator: Character, CaseIterable, Sendable {
        case plus = "+"
        case minus = "−"
        case times = "×"
        case dividedBy = "÷"
    }

    enum Key: Equatable, Sendable {
        case digit(Int)
        case separator
        case operation(Operator)
        case equals
        case delete
    }

    /// Digits, "." and operator symbols, whatever the locale. Shown with the locale's separator.
    private(set) var raw: String
    let fractionDigits: Int

    init(_ raw: String = "", fractionDigits: Int) {
        self.raw = raw
        self.fractionDigits = fractionDigits
    }

    init(value: Decimal, fractionDigits: Int) {
        self.init(Self.plain(value, fractionDigits: fractionDigits), fractionDigits: fractionDigits)
    }

    var isEmpty: Bool { raw.isEmpty }

    /// A sum still to be worked out, rather than a plain number.
    var hasOperator: Bool { raw.contains { Operator(rawValue: $0) != nil } }

    /// A sum with a number after its operator, so it has a result worth showing: "12+2", not "12+".
    var isCompleteSum: Bool {
        guard hasOperator, let last = raw.last else { return false }
        return Operator(rawValue: last) == nil
    }

    mutating func press(_ key: Key) {
        switch key {
        case .digit(let digit):
            var number = lastNumber
            if number == "0" { raw.removeLast(); number = "" }
            let parts = number.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count == 2 {
                guard parts[1].count < fractionDigits else { return }
            } else if number.count >= Self.maxWholeDigits {
                return
            }
            guard raw.count < Self.maxLength else { return }
            raw.append(String(digit))
        case .separator:
            guard fractionDigits > 0, !lastNumber.contains("."), raw.count < Self.maxLength else { return }
            raw += lastNumber.isEmpty ? "0." : "."
        case .operation(let operation):
            guard !raw.isEmpty else { return }
            if let last = raw.last, Operator(rawValue: last) != nil { raw.removeLast() }
            if raw.last == "." { raw.removeLast() }
            // A finished sum gives way to its result, as on a calculator: "12+2", then "+",
            // is "14+", which keeps the line short. One that can't be worked out stays put.
            if hasOperator {
                guard let value else { return }
                raw = Self.plain(value, fractionDigits: fractionDigits)
            }
            guard raw.count < Self.maxLength else { return }
            raw.append(operation.rawValue)
        case .equals:
            guard hasOperator else { return }
            raw = value.map { Self.plain($0, fractionDigits: fractionDigits) } ?? raw
        case .delete:
            if !raw.isEmpty { raw.removeLast() }
        }
    }

    /// Worked out and rounded to the field's precision; nil while it can't be (nothing typed,
    /// a division by zero) or comes out below zero.
    var value: Decimal? {
        var terms: [Decimal] = []
        var pending: Operator?
        var current = ""
        func close() -> Bool {
            guard !current.isEmpty, let number = Decimal(string: current, locale: Locale(identifier: "en_US_POSIX")) else {
                return current.isEmpty && pending == nil
            }
            switch pending {
            case .times?:
                guard let last = terms.popLast() else { return false }
                terms.append(last * number)
            case .dividedBy?:
                guard let last = terms.popLast(), number != 0 else { return false }
                terms.append(last / number)
            case .minus?:
                terms.append(-number)
            case .plus?, nil:
                terms.append(number)
            }
            current = ""
            return true
        }
        for character in raw {
            if let operation = Operator(rawValue: character) {
                guard close() else { return nil }
                pending = operation
            } else {
                current.append(character)
            }
        }
        // A trailing operator is ignored: "12×" is still 12.
        if !current.isEmpty { guard close() else { return nil } }
        guard !terms.isEmpty else { return nil }
        var total = terms.reduce(0, +)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &total, fractionDigits, .plain)
        return rounded < 0 ? nil : rounded
    }

    /// The sum as typed, with the locale's separator; "" when empty.
    func display(locale: Locale = .current) -> String {
        let separator = locale.decimalSeparator ?? "."
        return raw.replacingOccurrences(of: ".", with: separator)
    }

    /// The worked-out value as text, for the right of "12×44=528".
    func result(locale: Locale = .current) -> String? {
        value.map { $0.formatted(.number.grouping(.never).precision(.fractionLength(0...fractionDigits)).locale(locale)) }
    }

    private var lastNumber: String {
        String(raw.reversed().prefix { Operator(rawValue: $0) == nil }.reversed())
    }

    /// Rounded half away from zero first: formatting alone rounds half to even.
    private static func plain(_ value: Decimal, fractionDigits: Int) -> String {
        var exact = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, fractionDigits, .plain)
        return rounded.formatted(.number.grouping(.never).precision(.fractionLength(0...fractionDigits)).locale(Locale(identifier: "en_US_POSIX")))
    }

    private static let maxWholeDigits = 12
    private static let maxLength = 40
}
