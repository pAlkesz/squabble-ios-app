import FirebaseCore
import FirebaseFunctions
import Foundation

nonisolated final class FirebaseMemberRemovalService: MemberRemovalService {
    private var functions: Functions? {
        FirebaseApp.app() == nil ? nil : Functions.functions()
    }

    func remove(_ uid: String, from groupID: String) async throws(MemberRemovalError) {
        guard let functions else { throw .unavailable }
        do {
            _ = try await functions.httpsCallable("removeMember").call(["groupId": groupID, "uid": uid])
        } catch {
            throw Self.removalError(for: error)
        }
    }

    private static func removalError(for error: any Error) -> MemberRemovalError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain { return .needsInternet }
        guard nsError.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: nsError.code) else {
            return .unavailable
        }
        // The function names the reason in its message.
        switch (code, nsError.localizedDescription) {
        case (.failedPrecondition, "unsettled"): return .unsettled
        case (.failedPrecondition, "archived"): return .archived
        case (.permissionDenied, "not-creator"): return .notCreator
        case (.unavailable, _), (.deadlineExceeded, _): return .needsInternet
        default: return .unavailable
        }
    }
}
