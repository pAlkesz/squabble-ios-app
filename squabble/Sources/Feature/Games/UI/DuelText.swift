import Foundation

/// The lines a challenge duel shows, in the reader's language (docs/specs/games.md).
enum DuelText {
    static var title: String {
        String(localized: "Challenge", comment: "Challenge: the long-press action on a bill that starts a duel with its payer, and the duel sheet's title.")
    }

    /// "Béla challenges “Pizza”".
    static func headline(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.challengerID == me {
            return String(localized: "You challenge “\(duel.billTitle)”", comment: "Challenge duel: the user challenged a bill; its title.")
        }
        let name = BillText.name(of: duel.challengerID, in: group)
        return String(localized: "\(name) challenges “\(duel.billTitle)”", comment: "Challenge duel: someone challenged a bill; their name, then its title.")
    }

    /// The quiet line in the chat (docs/specs/games.md, "Where it shows"): one per duel, which
    /// follows it as it goes. "Anna challenged “Dinner”. The bill held."
    static func line(_ duel: Duel, bill: Bill?, in group: SquabbleGroup, me: String?) -> String {
        let raised = duel.challengerID == me
            ? String(localized: "You challenged “\(duel.billTitle)”", comment: "Challenge chat line: the reader challenged a bill; its title. More may follow after it.")
            : String(localized: "\(BillText.name(of: duel.challengerID, in: group)) challenged “\(duel.billTitle)”", comment: "Challenge chat line: someone challenged a bill; their name, then its title. More may follow after it.")
        let outcome: String? = switch duel.status(bill: bill, in: group) {
        case .open:
            nil
        case .decided:
            switch duel.result {
            case .defender: String(localized: "The bill held.", comment: "Challenge chat line: after 'X challenged “Bill”', when the payer won.")
            case .challenger: String(localized: "Touché.", comment: "Challenge chat line: after 'X challenged “Bill”', when the challenger won.")
            case .draw, nil: String(localized: "Stalemate.", comment: "Challenge chat line: after 'X challenged “Bill”', on a draw.")
            }
        case .declined:
            duel.defenderID == me
                ? String(localized: "You backed down.", comment: "Challenge duel: the user, the bill's payer, refused the duel.")
                : String(localized: "\(BillText.name(of: duel.defenderID, in: group)) backed down.", comment: "Challenge duel: the bill's payer refused the duel; their name.")
        case .withdrawn:
            String(localized: "Then thought better of it.", comment: "Challenge chat line: after 'X challenged “Bill”', when they withdrew it.")
        case .cancelled:
            String(localized: "The duel was called off.", comment: "Challenge chat line: after 'X challenged “Bill”', when the bill was deleted or a player left.")
        }
        guard let outcome else { return raised }
        return String(localized: "\(raised). \(outcome)", comment: "Challenge chat line: the challenge, then how it ended. Keep the full stop between them.")
    }

    /// Where the duel stands, for the duel sheet.
    static func state(_ duel: Duel, bill: Bill?, in group: SquabbleGroup, me: String?) -> String {
        switch duel.status(bill: bill, in: group) {
        case .open:
            return openState(duel, in: group, me: me)
        case .declined:
            if duel.defenderID == me {
                return String(localized: "You backed down.", comment: "Challenge duel: the user, the bill's payer, refused the duel.")
            }
            return String(localized: "\(BillText.name(of: duel.defenderID, in: group)) backed down.", comment: "Challenge duel: the bill's payer refused the duel; their name.")
        case .withdrawn:
            if duel.challengerID == me {
                return String(localized: "You sheathed your sword. Wise.", comment: "Challenge duel: the user took their challenge back.")
            }
            return String(localized: "\(BillText.name(of: duel.challengerID, in: group)) sheathed their sword.", comment: "Challenge duel: the challenger took the challenge back; their name.")
        case .cancelled:
            return duel.effectiveCancelReason(bill: bill, in: group) == .billDeleted
                ? String(localized: "The bill vanished. Duel's off.", comment: "Challenge duel: cancelled because the bill was deleted.")
                : String(localized: "Someone fled the arena. Duel's off.", comment: "Challenge duel: cancelled because a player left the squabble.")
        case .decided:
            return verdictLine(duel, in: group, me: me)
        }
    }

    private static func openState(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.awaitsPlay(from: me) {
            if duel.defenderID == me, !duel.hasStarted(me) {
                return String(localized: "Three questions, 20 seconds each. Answer them, or decline, if you dare.", comment: "Challenge duel: the bill's payer still has to play.")
            }
            return String(localized: "You have questions left. Finish what you started.", comment: "Challenge duel: the user started their quiz and hasn't finished it.")
        }
        let waitingFor = duel.awaitsPlay(from: duel.challengerID) ? duel.challengerID : duel.defenderID
        if duel.isPlayer(me) {
            return String(localized: "Your round's done. Waiting for \(BillText.name(of: waitingFor, in: group)).", comment: "Challenge duel: the user finished their quiz, the other player hasn't; their name.")
        }
        return String(localized: "Waiting for \(BillText.name(of: waitingFor, in: group)).", comment: "Challenge duel: someone else's duel, waiting on a player; their name.")
    }

    /// Under the stamp: who won, in a sentence.
    static func verdictLine(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.result == .draw {
            return String(localized: "Neck and neck. The bill stands, and so does the grudge.", comment: "Challenge duel: a draw.")
        }
        guard let winner = duel.winner else { return "" }
        if duel.lapsed, duel.result == .challenger, !duel.hasStarted(duel.defenderID) {
            let noShow = BillText.name(of: duel.defenderID, in: group, me: me)
            return String(localized: "\(noShow) didn't show up. The bill stands anyway.", comment: "Challenge duel: the 48 hours ran out without the payer playing; the payer's name (or You).")
        }
        if winner == me {
            return String(localized: "You won. The bill doesn't care.", comment: "Challenge duel: the user won the duel; the bill stays the same.")
        }
        return String(localized: "\(BillText.name(of: winner, in: group)) won. The bill stands.", comment: "Challenge duel: someone won the duel; their name.")
    }

    /// The stamp's big words.
    static func stamp(_ result: Duel.Result) -> String {
        switch result {
        case .defender: String(localized: "BILL DEFENDED", comment: "Challenge duel: the stamp when the bill's payer wins. Upper case.")
        case .challenger: String(localized: "TOUCHÉ", comment: "Challenge duel: the stamp when the challenger wins. Upper case.")
        case .draw: String(localized: "STALEMATE", comment: "Challenge duel: the stamp on a draw. Upper case.")
        }
    }

    /// The stamp's small print, for a challenger's win.
    static func stampSubline(_ duel: Duel) -> String? {
        guard duel.result == .challenger else { return nil }
        return duel.lapsed && !duel.hasStarted(duel.defenderID)
            ? String(localized: "the defence didn't show up", comment: "Challenge duel: under the TOUCHÉ stamp when the payer never answered. Lower case.")
            : String(localized: "but you're still paying", comment: "Challenge duel: under the TOUCHÉ stamp: the bill doesn't change. Lower case.")
    }

    /// "2/3 · 14.2 s".
    static func score(_ score: DuelScore) -> String {
        String(localized: "\(score.correct)/\(Duel.questionCount) · \(score.formattedTime)", comment: "Challenge duel: a player's score; right answers out of the questions, then their total time.")
    }

    /// The letter before a choice: A, B, C, D.
    static func letter(_ index: Int) -> String {
        ["A", "B", "C", "D"][min(max(index, 0), 3)]
    }
}
