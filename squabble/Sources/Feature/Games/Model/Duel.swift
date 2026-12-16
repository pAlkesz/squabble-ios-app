import Foundation

/// An Objection! duel (docs/specs/games.md): someone with a share in a bill challenges its payer
/// to rock-paper-scissors. Only Cloud Functions write it; the bill never changes, whatever happens.
nonisolated struct Duel: Identifiable, Equatable, Sendable {
    enum Status: String, Sendable {
        case open
        case declined
        case withdrawn
        case decided
        case cancelled
    }

    enum Result: String, Sendable {
        /// The objection is sustained.
        case challenger
        /// Overruled: the payer won.
        case defender
        /// Three ties, or nobody showed up: a hung jury.
        case draw
    }

    enum CancelReason: String, Sendable {
        case billDeleted
        case playerGone
    }

    struct Round: Equatable, Sendable {
        let round: Int
        let challenger: DuelMove
        let defender: DuelMove
    }

    static let maxRounds = 3

    let id: String
    let billID: String
    /// A copy, for a bill that isn't loaded.
    var billTitle: String
    let challengerID: String
    let defenderID: String
    var status: Status
    var round: Int
    /// Who has moved in this round; never what.
    var moved: [String]
    var result: Result?
    /// Decided because a round ran out rather than by playing it.
    var lapsed = false
    var cancelReason: CancelReason?
    /// The rounds played, both moves shown, once each was decided.
    var revealed: [Round]
    var createdAt: Date?
    var decidedAt: Date?
    /// When this round runs out.
    var expiresAt: Date?
    var reactions: [String: String] = [:]

    func isPlayer(_ uid: String?) -> Bool {
        uid == challengerID || uid == defenderID
    }

    func hasMoved(_ uid: String?) -> Bool {
        uid.map(moved.contains) ?? false
    }

    /// The opponent of `uid`, who must be a player.
    func opponent(of uid: String) -> String {
        uid == challengerID ? defenderID : challengerID
    }

    /// What the chat shows: an open duel whose bill has gone, or one of whose players has left,
    /// reads as cancelled straight away; the server records it on the next move or when the
    /// round runs out.
    func status(bill: Bill?, in group: SquabbleGroup) -> Status {
        guard status == .open else { return status }
        return effectiveCancelReason(bill: bill, in: group) == nil ? .open : .cancelled
    }

    func effectiveCancelReason(bill: Bill?, in group: SquabbleGroup) -> CancelReason? {
        if let cancelReason { return cancelReason }
        guard status == .open else { return nil }
        if bill?.isDeleted == true { return .billDeleted }
        let members = Set(group.currentMembers.map(\.id))
        if !members.contains(challengerID) || !members.contains(defenderID) { return .playerGone }
        return nil
    }

    /// The user can still play in this round.
    func awaitsMove(from uid: String?) -> Bool {
        status == .open && isPlayer(uid) && !hasMoved(uid)
    }

    /// The payer can still back out: they haven't played yet.
    func canDecline(_ uid: String?) -> Bool {
        status == .open && uid == defenderID && round == 1 && !hasMoved(defenderID)
    }

    /// The challenger can still take it back: the payer hasn't answered.
    func canWithdraw(_ uid: String?) -> Bool {
        status == .open && uid == challengerID && round == 1 && !hasMoved(defenderID)
    }

    /// Who won, by uid; nil for a draw or a duel that isn't decided.
    var winner: String? {
        switch result {
        case .challenger: challengerID
        case .defender: defenderID
        case .draw, nil: nil
        }
    }
}

extension Duel: FeedItem {}
