import FirebaseCore
import FirebaseFunctions
import Foundation

nonisolated final class FirebaseGroupCurrencyService: GroupCurrencyService {
    private var functions: Functions? {
        FirebaseApp.app() == nil ? nil : Functions.functions()
    }

    func changeCurrency(of groupID: String, to currencyCode: String) async throws(CurrencyChangeError) {
        guard let functions else { throw .unavailable }
        do {
            _ = try await functions.httpsCallable("changeGroupCurrency").call(["groupId": groupID, "currency": currencyCode])
        } catch {
            throw Self.changeError(for: error)
        }
    }

    private static func changeError(for error: any Error) -> CurrencyChangeError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain { return .needsInternet }
        guard nsError.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: nsError.code) else {
            return .unavailable
        }
        switch code {
        case .failedPrecondition:
            // The function names the reason in its message.
            switch nsError.localizedDescription {
            case "unsettled": return .unsettled
            case "converting": return .converting
            case "unconvertible": return .unconvertible
            case "claiming": return .claiming
            case "archived": return .archived
            default: return .unavailable
            }
        case .aborted: return .converting
        case .unavailable, .deadlineExceeded: return .needsInternet
        default: return .unavailable
        }
    }
}
