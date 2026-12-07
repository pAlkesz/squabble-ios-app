import Foundation

/// A message in a squabble's chat (docs/specs/chat.md). Text only in v1; bills and
/// settlements join the timeline from their own collections once they exist.
nonisolated struct ChatMessage: Identifiable, Equatable, Sendable {
    static let maxLength = 2000
    /// The quick reactions offered on long press.
    static let quickReactions = ["❤️", "😂", "😮", "😢", "🙄", "👍"]

    let id: String
    let authorID: String
    /// Nil only for a message whose server time hasn't been estimated yet.
    var createdAt: Date?
    var text: String
    var replyTo: ChatReply?
    /// A membership line rather than something someone wrote; its text is empty.
    var event: ChatEvent?
    /// One emoji per member, by uid.
    var reactions: [String: String] = [:]
    var deletedAt: Date?
    /// Written to the local cache but not yet to the server. A pending reaction on a sent
    /// message doesn't count.
    var isPending = false
    /// The server refused it, so it's only on this phone, kept until it's sent again or
    /// discarded. Firestore takes a refused write back out of its cache, so this one is the
    /// app's own copy.
    /// Refused, and not being sent again right now.
    var isFailed: Bool { failedAt != nil && !isPending }
    /// Refused at least once: it keeps its line under the bubble ("Not sent", or "Sending…" while
    /// it's tried again), so trying again doesn't change the row's height.
    var wasRefused: Bool { failedAt != nil }
    /// When the last refusal came back, so the "Not sent" line animates in only as it happens.
    var failedAt: Date?

    var isDeleted: Bool { deletedAt != nil }

    /// Reactions grouped for the chips under the message: most used first, then in the
    /// order of the quick reactions, so the chips don't jump around.
    var reactionCounts: [(emoji: String, count: Int)] { Self.reactionCounts(of: reactions) }

    /// Any entry's reactions (a message's or a bill's), grouped as above.
    static func reactionCounts(of reactions: [String: String]) -> [(emoji: String, count: Int)] {
        let counts = Dictionary(grouping: reactions.values, by: { $0 }).mapValues(\.count)
        return counts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            let order = { (emoji: String) in Self.quickReactions.firstIndex(of: emoji) ?? Int.max }
            if order(lhs.key) != order(rhs.key) { return order(lhs.key) < order(rhs.key) }
            return lhs.key < rhs.key
        }
        .map { (emoji: $0.key, count: $0.value) }
    }
}
