import Foundation

/// A membership line in the chat (docs/specs/chat.md, "Membership lines"): someone was invited,
/// added, joined, declined, had their invitation taken back, or was removed. Written by the
/// Cloud Functions into the messages collection; the message's author is who did it.
nonisolated struct ChatEvent: Equatable, Sendable {
    enum Kind: String, Sendable {
        case invited, added, joined, declined, withdrawn, removed
    }

    let kind: Kind
    /// Who it happened to; the same as the author for joined and declined.
    let subjectID: String
    /// Their name when it happened, for when they're no longer in the squabble's lists. Blank
    /// once they've deleted their account.
    let subjectName: String
}
