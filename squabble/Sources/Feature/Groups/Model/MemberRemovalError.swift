import Foundation

nonisolated enum MemberRemovalError: Error, Equatable, LocalizedError {
    case unsettled
    case notCreator
    case archived
    case needsInternet
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unsettled:
            String(localized: "They still owe or are owed money here. Settle up first, then show them the door.", comment: "Removing a member: refused while their balance isn't zero.")
        case .notCreator:
            String(localized: "Only whoever started the squabble can do that.", comment: "Squabble settings: archive or delete tried by someone who isn't the creator.")
        case .archived:
            String(localized: "This squabble is archived, so nothing changes any more.", comment: "Squabble currency change error: archived.")
        case .needsInternet:
            String(localized: "Removing someone needs an internet connection.", comment: "Removing a member: offline.")
        case .unavailable:
            String(localized: "Couldn't reach Squabble. Try again in a moment.", comment: "Invite error: the server call failed.")
        }
    }
}
