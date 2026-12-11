/// Every analytics event the app logs, in one place. Parameters never carry what users wrote,
/// photographed or paid.
nonisolated enum AnalyticsEvent: String, Sendable {
    /// A receipt went from the review page into the bill form (docs/specs/receipt-scanning.md,
    /// "Deciding afterwards"): `reader`, `seconds`, `lines`, `adds_up`, `edited_rows`, `tried_other`.
    case receiptScanned = "receipt_scanned"
    /// A reader gave up: `reader`, `reason`.
    case receiptReadFailed = "receipt_read_failed"
}
