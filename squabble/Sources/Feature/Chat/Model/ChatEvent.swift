import Foundation

/// A membership line in the chat (docs/specs/chat.md, "Membership lines"): someone started the
/// squabble, was invited, added, joined, declined, had their invitation taken back, was removed,
/// or left. Written by the Cloud Functions into the messages collection; the message's author is
/// who did it.
nonisolated struct ChatEvent: Equatable, Sendable {
    enum Kind: String, Sendable {
        case started, invited, added, joined, declined, withdrawn, removed, left
    }

    let kind: Kind
    /// Who it happened to; the same as the author for started, joined, declined and left.
    let subjectID: String
    /// Their name when it happened, for when they're no longer in the squabble's lists. Blank
    /// once they've deleted their account.
    let subjectName: String
}
