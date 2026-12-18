import Foundation

/// An Objection! duel (docs/specs/games.md): someone with a share in a bill challenges its payer
/// to a three-question trivia quiz, each in their own time. Only Cloud Functions write it, bar
/// reactions and `seenBy`; the bill never changes, whatever happens.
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
        /// A dead heat, or nobody got anything right: a hung jury.
        case draw
    }

    enum CancelReason: String, Sendable {
        case billDeleted
        case playerGone
    }

    static let questionCount = 3
    /// A verdict the player hasn't opened stays in their waiting-on-you bar this long.
    static let verdictNewsLasts: TimeInterval = 7 * 24 * 60 * 60

    let id: String
    let billID: String
    /// A copy, for a bill that isn't loaded.
    var billTitle: String
    let challengerID: String
    let defenderID: String
    var status: Status
    /// How many questions each player has been asked; never how they did.
    var progress: [String: Int]
    var result: Result?
    /// Decided because the 48 hours ran out rather than by both finishing.
    var lapsed = false
    var cancelReason: CancelReason?
    /// Both quizzes, once decided.
    var reveal: DuelReveal?
    /// Players who have opened the verdict.
    var seenBy: [String] = []
    var createdAt: Date?
    var decidedAt: Date?
    /// When the 48 hours run out.
    var expiresAt: Date?

    func isPlayer(_ uid: String?) -> Bool {
        uid == challengerID || uid == defenderID
    }

    /// The opponent of `uid`, who must be a player.
    func opponent(of uid: String) -> String {
        uid == challengerID ? defenderID : challengerID
    }

    func asked(_ uid: String?) -> Int {
        uid.flatMap { progress[$0] } ?? 0
    }

    func hasStarted(_ uid: String?) -> Bool {
        asked(uid) > 0
    }

    /// What the chat shows: an open duel whose bill has gone, or one of whose players has left,
    /// reads as cancelled straight away; the server records it on the next answer or when it
    /// runs out.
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

    /// The user still has questions to answer.
    func awaitsPlay(from uid: String?) -> Bool {
        status == .open && isPlayer(uid) && asked(uid) < Self.questionCount
    }

    /// The payer can still back out: they haven't seen a question.
    func canDecline(_ uid: String?) -> Bool {
        status == .open && uid == defenderID && !hasStarted(defenderID)
    }

    /// The challenger can still take it back: the payer hasn't started.
    func canWithdraw(_ uid: String?) -> Bool {
        status == .open && uid == challengerID && !hasStarted(defenderID)
    }

    /// A player's verdict they haven't opened, from the last week.
    func hasUnseenVerdict(for uid: String?, now: Date = .now) -> Bool {
        guard status == .decided, let uid, isPlayer(uid), !seenBy.contains(uid) else { return false }
        return now.timeIntervalSince(decidedAt ?? now) < Self.verdictNewsLasts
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
