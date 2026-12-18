import Foundation

/// A membership line in the chat (docs/specs/chat.md, "Membership lines"): someone started the
/// squabble, was invited, added, joined, declined, had their invitation taken back, was removed,
/// or left; or the quiet line a challenge leaves (docs/specs/games.md). Written by the Cloud
/// Functions into the messages collection; the message's author is who did it.
nonisolated struct ChatEvent: Equatable, Sendable {
    enum Kind: String, Sendable {
        case started, invited, added, joined, declined, withdrawn, removed, left
        /// Someone challenged a bill (stored as "objection"); the line follows the duel (`duelID`), and its subject is the payer.
        case challenge = "objection"
    }

    let kind: Kind
    /// Who it happened to; the same as the author for started, joined, declined and left.
    let subjectID: String
    /// Their name when it happened, for when they're no longer in the squabble's lists. Blank
    /// once they've deleted their account.
    let subjectName: String
    /// The duel a challenge line is about.
    var duelID: String?
}
