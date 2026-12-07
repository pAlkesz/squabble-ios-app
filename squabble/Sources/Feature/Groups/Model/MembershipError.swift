import Foundation

nonisolated enum MembershipError: Error, Equatable, LocalizedError {
    case unsettled
    case notCreator
    /// Only whoever sent an invitation, or the creator, takes it back.
    case notInviter
    case archived
    case needsInternet
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unsettled:
            String(localized: "They still owe or are owed money here. Settle up first, then show them the door.", comment: "Removing a member: refused while their balance isn't zero.")
        case .notCreator:
            String(localized: "Only whoever started the squabble can do that.", comment: "Squabble settings: archive or delete tried by someone who isn't the creator.")
        case .notInviter:
            String(localized: "Only whoever sent the invitation, or started the squabble, can take it back.", comment: "Withdrawing an invitation: refused for anyone else.")
        case .archived:
            String(localized: "This squabble is archived, so nothing changes any more.", comment: "Squabble currency change error: archived.")
        case .needsInternet:
            String(localized: "That needs an internet connection.", comment: "Removing a member or withdrawing an invitation: offline.")
        case .unavailable:
            String(localized: "Couldn't reach Squabble. Try again in a moment.", comment: "Invite error: the server call failed.")
        }
    }
}
