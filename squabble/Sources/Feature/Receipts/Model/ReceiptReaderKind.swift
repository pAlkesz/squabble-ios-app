/// Which reader turns a receipt into lines (docs/specs/receipt-scanning.md, "The readers").
nonisolated enum ReceiptReaderKind: String, CaseIterable, Sendable {
    /// Apple's on-device model, on the text the phone recognised.
    case onDevice
    /// Claude Haiku through the `parseReceipt` Cloud Function, with the photo.
    case cloud

    var other: ReceiptReaderKind { self == .onDevice ? .cloud : .onDevice }

    /// The choice is remembered on this phone only.
    static let storageKey = "receiptReader"
}
