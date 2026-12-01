import Foundation

/// One thing in a squabble's timeline.
nonisolated enum ChatEntry: Identifiable, Equatable, Sendable {
    case message(ChatMessage)
    case bill(Bill)
    case settlement(Settlement)

    var id: String {
        switch self {
        case .message(let message): message.id
        case .bill(let bill): bill.id
        case .settlement(let settlement): settlement.id
        }
    }

    var createdAt: Date? {
        switch self {
        case .message(let message): message.createdAt
        case .bill(let bill): bill.createdAt
        case .settlement(let settlement): settlement.createdAt
        }
    }

    /// A message the server refused (`ChatMessage.isFailed`); bills and settlements don't fail
    /// that way.
    var isFailed: Bool {
        if case .message(let message) = self { message.isFailed } else { false }
    }

    var isPending: Bool {
        switch self {
        case .message(let message): message.isPending
        case .bill(let bill): bill.isPending
        case .settlement(let settlement): settlement.isPending
        }
    }

    /// The feeds in one, oldest first. Where one has been loaded further back than the other,
    /// it waits for it, so nothing turns up later in the middle of what's been read.
    /// The user's messages not yet confirmed by the server (`ChatOutbox`) go in by the time they
    /// were written, in place of the feed's copy: the outbox knows one is being tried again.
    static func merged(
        _ messages: PagedFeed<ChatMessage>,
        _ bills: PagedFeed<Bill>,
        _ settlements: PagedFeed<Settlement> = PagedFeed(),
        failed: [ChatMessage] = [],
        now: Date = .now
    ) -> [ChatEntry] {
        let since = [messages.loadedSince, bills.loadedSince, settlements.loadedSince].compactMap(\.self).max()
        let local = Set(failed.map(\.id))
        let entries = messages.items.filter { !local.contains($0.id) }.map(ChatEntry.message) + bills.items.map(ChatEntry.bill)
            + settlements.items.map(ChatEntry.settlement)
        return (entries + failed.map(ChatEntry.message))
            .filter { since == nil || ($0.createdAt ?? now) >= since ?? .distantPast }
            .enumerated()
            .sorted { lhs, rhs in
                let left = lhs.element.createdAt ?? now, right = rhs.element.createdAt ?? now
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            .map(\.element)
    }
}
