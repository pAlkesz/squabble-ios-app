import Foundation

/// One thing in a squabble's timeline.
nonisolated enum ChatEntry: Identifiable, Equatable, Sendable {
    case message(ChatMessage)
    case bill(Bill)
    case settlement(Settlement)
    case reminder(Reminder)
    case duel(Duel)

    var id: String {
        switch self {
        case .message(let message): message.id
        case .bill(let bill): bill.id
        case .settlement(let settlement): settlement.id
        case .reminder(let reminder): reminder.id
        case .duel(let duel): duel.id
        }
    }

    var createdAt: Date? {
        switch self {
        case .message(let message): message.createdAt
        case .bill(let bill): bill.createdAt
        case .settlement(let settlement): settlement.createdAt
        case .reminder(let reminder): reminder.createdAt
        case .duel(let duel): duel.createdAt
        }
    }

    /// A message the server refused (`ChatMessage.isFailed`); the others don't fail
    /// that way.
    var isFailed: Bool {
        if case .message(let message) = self { message.isFailed } else { false }
    }

    /// A line the functions write when someone starts, joins or leaves ("Zoli started the
    /// squabble"), rather than anything a person posted.
    var isMembershipLine: Bool {
        if case .message(let message) = self { message.event != nil } else { false }
    }

    /// What the timeline shows: nothing while there are only membership lines, so a squabble
    /// nobody has posted in yet still gets its "ready" state instead of a lone start line.
    static func timeline(_ entries: [ChatEntry]) -> [ChatEntry] {
        entries.allSatisfy(\.isMembershipLine) ? [] : entries
    }

    var isPending: Bool {
        switch self {
        case .message(let message): message.isPending
        case .bill(let bill): bill.isPending
        case .settlement(let settlement): settlement.isPending
        case .reminder(let reminder): reminder.isPending
        case .duel: false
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
        _ reminders: PagedFeed<Reminder> = PagedFeed(),
        _ duels: PagedFeed<Duel> = PagedFeed(),
        failed: [ChatMessage] = [],
        now: Date = .now
    ) -> [ChatEntry] {
        let since = [messages.loadedSince, bills.loadedSince, settlements.loadedSince, reminders.loadedSince, duels.loadedSince].compactMap(\.self).max()
        let local = Set(failed.map(\.id))
        let entries = messages.items.filter { !local.contains($0.id) }.map(ChatEntry.message) + bills.items.map(ChatEntry.bill)
            + settlements.items.map(ChatEntry.settlement) + reminders.items.map(ChatEntry.reminder) + duels.items.map(ChatEntry.duel)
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
