import Foundation

nonisolated enum DuelError: Error, Equatable, LocalizedError {
    /// Someone challenged first, or the user already has.
    case alreadyChallenged
    /// The bill, a player or the duel isn't what it was: someone got there first.
    case tooLate
    case needsInternet
    case unavailable

    var errorDescription: String? {
        switch self {
        case .alreadyChallenged:
            String(localized: "There's already a duel on this bill. One at a time.", comment: "Challenge error: the bill already has an open duel, or the user already challenged it.")
        case .tooLate:
            String(localized: "Too late, the duel moved on without you.", comment: "Challenge error: the duel or bill changed before the move went through.")
        case .needsInternet:
            String(localized: "Duels need an internet connection. No swordplay offline.", comment: "Challenge error: offline.")
        case .unavailable:
            String(localized: "Couldn't reach Squabble. Try again in a moment.", comment: "Invite error: the server call failed.")
        }
    }
}
