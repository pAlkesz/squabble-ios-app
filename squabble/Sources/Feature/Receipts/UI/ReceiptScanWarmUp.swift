/// Loads what the scan page asks about as it appears, once the bill sheet has settled: the first
/// ask loads VisionKit and Foundation Models, and on a phone that stalled the main thread long
/// enough that the first push of the scan page had no animation.
enum ReceiptScanWarmUp {
    @MainActor static func run() async {
        // After the sheet's own animation, so this doesn't stutter it instead.
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        await Task.detached(priority: .utility) {
            _ = OnDeviceReceiptReader.unavailability
        }.value
        _ = DocumentScanner.isSupported
    }
}
