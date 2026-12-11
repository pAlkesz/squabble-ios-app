import FirebaseCore
import FirebaseFunctions
import Foundation

/// Claude Haiku through the `parseReceipt` callable, which gets the photo and the phone's text.
/// The project pays, ten scans per person a day (docs/specs/receipt-scanning.md, "Claude (cloud)").
nonisolated struct CloudReceiptReader: ReceiptReader {
    private var functions: Functions? {
        FirebaseApp.app() == nil ? nil : Functions.functions()
    }

    func read(_ page: ReceiptPage) async throws(ReceiptReadError) -> ReceiptScan {
        guard let functions else { throw .failed }
        let callable = functions.httpsCallable("parseReceipt")
        // Reading a long receipt takes a while; the default 70 s is plenty, but say so.
        callable.timeoutInterval = 90
        let payload: [String: Any] = [
            "images": page.jpegs.map { $0.base64EncodedString() },
            "text": String(page.text.prefix(20_000)),
        ]
        let data: Any
        do {
            data = try await callable.call(payload).data
        } catch {
            throw Self.readError(for: error)
        }
        guard JSONSerialization.isValidJSONObject(data),
              let json = try? JSONSerialization.data(withJSONObject: data),
              let scan = try? JSONDecoder().decode(ReceiptScan.self, from: json)
        else { throw .failed }
        guard !scan.lines.isEmpty else { throw .notAReceipt }
        return scan
    }

    private static func readError(for error: any Error) -> ReceiptReadError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain { return .needsInternet }
        guard nsError.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: nsError.code) else {
            return .failed
        }
        switch (code, nsError.localizedDescription) {
        case (.resourceExhausted, _): return .dailyLimit
        case (.failedPrecondition, "not-a-receipt"): return .notAReceipt
        case (.unavailable, _), (.deadlineExceeded, _): return .needsInternet
        default:
            AppLog.error(error, "Cloud receipt reading failed")
            return .failed
        }
    }
}
