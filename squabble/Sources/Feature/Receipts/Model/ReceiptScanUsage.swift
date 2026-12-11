import Foundation

/// Today's cloud scans, as `parseReceipt` counts them in `users/{uid}/usage/receiptScans`
/// (docs/specs/receipt-scanning.md, "Limits"). Days are UTC, like the function's.
nonisolated struct ReceiptScanUsage: Equatable, Sendable {
    /// Must match `dailyLimit` in functions/src/receipts.ts.
    static let dailyLimit = 10
    /// The scan page only mentions the limit from here down.
    static let warningThreshold = 3

    /// The UTC day the count is for, as "yyyy-MM-dd".
    var day: String?
    var count: Int

    static let none = ReceiptScanUsage(day: nil, count: 0)

    func scansLeft(on date: Date) -> Int {
        guard day == Self.utcDay(date) else { return Self.dailyLimit }
        return max(0, Self.dailyLimit - count)
    }

    /// Only when few are left, so a free feature doesn't feel rationed.
    func warning(on date: Date) -> Int? {
        let left = scansLeft(on: date)
        return left > 0 && left <= Self.warningThreshold ? left : nil
    }

    /// After a scan the function counted.
    func addingScan(on date: Date) -> ReceiptScanUsage {
        let today = Self.utcDay(date)
        return ReceiptScanUsage(day: today, count: (day == today ? count : 0) + 1)
    }

    /// After the function said the day's scans are used up.
    static func exhausted(on date: Date) -> ReceiptScanUsage {
        ReceiptScanUsage(day: utcDay(date), count: dailyLimit)
    }

    static func utcDay(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
    }
}
