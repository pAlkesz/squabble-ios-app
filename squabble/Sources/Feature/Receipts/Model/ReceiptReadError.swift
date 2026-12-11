nonisolated enum ReceiptReadError: Error, Equatable, Sendable {
    enum Unavailable: Equatable, Sendable {
        case deviceNotEligible
        case appleIntelligenceOff
        case modelDownloading
    }

    /// The on-device reader can't run on this phone right now.
    case unavailable(Unavailable)
    /// Too long for the on-device model's context.
    case tooLong
    case needsInternet
    /// Ten cloud scans today already.
    case dailyLimit
    /// Nothing that looks like a receipt.
    case notAReceipt
    case failed
}
