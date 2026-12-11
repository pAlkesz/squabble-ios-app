/// Reads how many cloud scans the signed-in user has had today.
protocol ReceiptUsageRepository: Sendable {
    /// Nil when it can't be told (signed out, or no copy offline): the page then says nothing.
    func todaysUsage() async -> ReceiptScanUsage?
}
