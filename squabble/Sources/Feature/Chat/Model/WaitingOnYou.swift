import Foundation

/// What in a squabble waits on the reader, for the bar above the composer (docs/specs/chat.md,
/// "Waiting on you"): their move in a duel, a bill they haven't claimed from, a verdict they
/// haven't opened. Worked out from the squabble's duels and open bills, never from the loaded
/// chat: the thing may be older than what's loaded.
nonisolated enum WaitingOnYou {
    enum Item: Identifiable, Equatable, Sendable {
        /// The user still has questions to answer.
        case duelMove(Duel)
        case verdict(Duel)
        /// An open bill the user hasn't answered: items, or "I had nothing".
        case claims(Bill)

        var id: String {
            switch self {
            case .duelMove(let duel): "move-\(duel.id)"
            case .verdict(let duel): "verdict-\(duel.id)"
            case .claims(let bill): "claims-\(bill.id)"
            }
        }

        /// Things to do stay until they're done; a verdict can be waved away.
        var isDismissable: Bool {
            if case .verdict = self { true } else { false }
        }
    }

    /// Duels on a clock first (oldest deadline first), then open bills (oldest first), then
    /// verdicts. `bill` finds a duel's bill, so one whose bill has gone doesn't count.
    static func items(
        for uid: String,
        duels: [Duel],
        openBills: [Bill],
        group: SquabbleGroup,
        bill: (String) -> Bill?,
        now: Date = .now
    ) -> [Item] {
        guard !group.isArchived, group.currentMembers.contains(where: { $0.id == uid }) else { return [] }
        let moves = duels
            .filter { $0.awaitsPlay(from: uid) && $0.status(bill: bill($0.billID), in: group) == .open }
            .sorted { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }
            .map(Item.duelMove)
        let claims = openBills
            .filter { $0.isOpen && !$0.isDeleted && $0.unanswered(in: group).contains(uid) }
            .sorted { ($0.createdAt ?? now) < ($1.createdAt ?? now) }
            .map(Item.claims)
        let verdicts = duels
            .filter { $0.hasUnseenVerdict(for: uid, now: now) }
            .sorted { ($0.decidedAt ?? now) < ($1.decidedAt ?? now) }
            .map(Item.verdict)
        return moves + claims + verdicts
    }
}
