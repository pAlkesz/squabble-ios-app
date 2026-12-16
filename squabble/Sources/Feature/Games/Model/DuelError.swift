import Foundation

nonisolated enum DuelError: Error, Equatable, LocalizedError {
    /// Someone objected first, or the user already has.
    case alreadyObjected
    /// The bill, a player or the duel isn't what it was: someone got there first.
    case tooLate
    case needsInternet
    case unavailable

    var errorDescription: String? {
        switch self {
        case .alreadyObjected:
            String(localized: "There's already an objection on this bill. One trial at a time.", comment: "Objection! error: the bill already has an open duel, or the user already objected to it.")
        case .tooLate:
            String(localized: "Too late, the case has moved on without you.", comment: "Objection! error: the duel or bill changed before the move went through.")
        case .needsInternet:
            String(localized: "Duels need an internet connection. The court doesn't do offline.", comment: "Objection! error: offline.")
        case .unavailable:
            String(localized: "Couldn't reach Squabble. Try again in a moment.", comment: "Invite error: the server call failed.")
        }
    }
}
