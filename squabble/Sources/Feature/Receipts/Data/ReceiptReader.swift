/// Turns a photographed receipt into its lines; one per `ReceiptReaderKind`.
protocol ReceiptReader: Sendable {
    func read(_ page: ReceiptPage) async throws(ReceiptReadError) -> ReceiptScan
}
