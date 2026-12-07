import FirebaseCore
import FirebaseFunctions
import Foundation

nonisolated final class FirebaseMembershipService: MembershipService {
    private var functions: Functions? {
        FirebaseApp.app() == nil ? nil : Functions.functions()
    }

    func remove(_ uid: String, from groupID: String) async throws(MembershipError) {
        try await call("removeMember", groupID: groupID, uid: uid)
    }

    func withdrawInvitation(of uid: String, to groupID: String) async throws(MembershipError) {
        try await call("withdrawInvitation", groupID: groupID, uid: uid)
    }

    private func call(_ name: String, groupID: String, uid: String) async throws(MembershipError) {
        guard let functions else { throw .unavailable }
        do {
            _ = try await functions.httpsCallable(name).call(["groupId": groupID, "uid": uid])
        } catch {
            throw Self.membershipError(for: error)
        }
    }

    private static func membershipError(for error: any Error) -> MembershipError {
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
        case (.permissionDenied, "not-inviter"): return .notInviter
        case (.unavailable, _), (.deadlineExceeded, _): return .needsInternet
        default: return .unavailable
        }
    }
}
