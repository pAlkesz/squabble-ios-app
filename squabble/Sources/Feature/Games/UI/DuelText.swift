import Foundation

/// The lines an Objection! duel shows, in the reader's language (docs/specs/games.md).
enum DuelText {
    static var title: String {
        String(localized: "Objection!", comment: "Objection! duel: the long-press action on a bill that starts a duel with its payer, and the duel sheet's title.")
    }

    /// "Béla objects to “Pizza”".
    static func headline(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.challengerID == me {
            return String(localized: "You object to “\(duel.billTitle)”", comment: "Objection! duel: the user challenged a bill; its title.")
        }
        let name = BillText.name(of: duel.challengerID, in: group)
        return String(localized: "\(name) objects to “\(duel.billTitle)”", comment: "Objection! duel: someone challenged a bill; their name, then its title.")
    }

    /// The quiet line in the chat (docs/specs/games.md, "Where it shows"): one per duel, which
    /// follows it as it goes. "Anna objected to “Dinner”. Overruled."
    static func line(_ duel: Duel, bill: Bill?, in group: SquabbleGroup, me: String?) -> String {
        let raised = duel.challengerID == me
            ? String(localized: "You objected to “\(duel.billTitle)”", comment: "Objection! chat line: the reader objected to a bill; its title. More may follow after it.")
            : String(localized: "\(BillText.name(of: duel.challengerID, in: group)) objected to “\(duel.billTitle)”", comment: "Objection! chat line: someone objected to a bill; their name, then its title. More may follow after it.")
        let outcome: String? = switch duel.status(bill: bill, in: group) {
        case .open:
            nil
        case .decided:
            switch duel.result {
            case .defender: String(localized: "Overruled.", comment: "Objection! chat line: after 'X objected to “Bill”', when the payer won.")
            case .challenger: String(localized: "Sustained.", comment: "Objection! chat line: after 'X objected to “Bill”', when the challenger won.")
            case .draw, nil: String(localized: "Hung jury.", comment: "Objection! chat line: after 'X objected to “Bill”', on a draw.")
            }
        case .declined:
            duel.defenderID == me
                ? String(localized: "You declined to testify.", comment: "Objection! duel: the user, the bill's payer, refused the duel.")
                : String(localized: "\(BillText.name(of: duel.defenderID, in: group)) declined to testify.", comment: "Objection! duel: the bill's payer refused the duel; their name.")
        case .withdrawn:
            String(localized: "Then thought better of it.", comment: "Objection! chat line: after 'X objected to “Bill”', when they withdrew it.")
        case .cancelled:
            String(localized: "The case was dropped.", comment: "Objection! chat line: after 'X objected to “Bill”', when the bill was deleted or a player left.")
        }
        guard let outcome else { return raised }
        return String(localized: "\(raised). \(outcome)", comment: "Objection! chat line: the objection, then how it ended. Keep the full stop between them.")
    }

    /// Where the duel stands, for the duel sheet.
    static func state(_ duel: Duel, bill: Bill?, in group: SquabbleGroup, me: String?) -> String {
        switch duel.status(bill: bill, in: group) {
        case .open:
            return openState(duel, in: group, me: me)
        case .declined:
            if duel.defenderID == me {
                return String(localized: "You declined to testify.", comment: "Objection! duel: the user, the bill's payer, refused the duel.")
            }
            return String(localized: "\(BillText.name(of: duel.defenderID, in: group)) declined to testify.", comment: "Objection! duel: the bill's payer refused the duel; their name.")
        case .withdrawn:
            if duel.challengerID == me {
                return String(localized: "You withdrew the objection. Wise.", comment: "Objection! duel: the user took their objection back.")
            }
            return String(localized: "\(BillText.name(of: duel.challengerID, in: group)) withdrew the objection.", comment: "Objection! duel: the challenger took the objection back; their name.")
        case .cancelled:
            return duel.effectiveCancelReason(bill: bill, in: group) == .billDeleted
                ? String(localized: "The evidence went missing. Case dismissed.", comment: "Objection! duel: cancelled because the bill was deleted.")
                : String(localized: "Someone left the courtroom. Case dropped.", comment: "Objection! duel: cancelled because a player left the squabble.")
        case .decided:
            return verdictLine(duel, in: group, me: me)
        }
    }

    private static func openState(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.awaitsPlay(from: me) {
            if duel.defenderID == me, !duel.hasStarted(me) {
                return String(localized: "Three questions, 20 seconds each. Answer them, or decline, if you dare.", comment: "Objection! duel: the bill's payer still has to play.")
            }
            return String(localized: "You have questions left. Finish what you started.", comment: "Objection! duel: the user started their quiz and hasn't finished it.")
        }
        let waitingFor = duel.awaitsPlay(from: duel.challengerID) ? duel.challengerID : duel.defenderID
        if duel.isPlayer(me) {
            return String(localized: "Your case is in. Waiting for \(BillText.name(of: waitingFor, in: group)).", comment: "Objection! duel: the user finished their quiz, the other player hasn't; their name.")
        }
        return String(localized: "Waiting for \(BillText.name(of: waitingFor, in: group)).", comment: "Objection! duel: someone else's duel, waiting on a player; their name.")
    }

    /// Under the stamp: who won, in a sentence.
    static func verdictLine(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.result == .draw {
            return String(localized: "Neck and neck. The bill stands, and so does the grudge.", comment: "Objection! duel: a draw.")
        }
        guard let winner = duel.winner else { return "" }
        if duel.lapsed, duel.result == .challenger, !duel.hasStarted(duel.defenderID) {
            let noShow = BillText.name(of: duel.defenderID, in: group, me: me)
            return String(localized: "\(noShow) didn't show up. The bill stands anyway.", comment: "Objection! duel: the 48 hours ran out without the payer playing; the payer's name (or You).")
        }
        if winner == me {
            return String(localized: "You won. The bill doesn't care.", comment: "Objection! duel: the user won the duel; the bill stays the same.")
        }
        return String(localized: "\(BillText.name(of: winner, in: group)) won. The bill stands.", comment: "Objection! duel: someone won the duel; their name.")
    }

    /// The stamp's big words.
    static func stamp(_ result: Duel.Result) -> String {
        switch result {
        case .defender: String(localized: "OBJECTION OVERRULED", comment: "Objection! duel: the stamp when the bill's payer wins. Upper case.")
        case .challenger: String(localized: "SUSTAINED", comment: "Objection! duel: the stamp when the challenger wins. Upper case.")
        case .draw: String(localized: "HUNG JURY", comment: "Objection! duel: the stamp on a draw. Upper case.")
        }
    }

    /// The stamp's small print, for a sustained objection.
    static func stampSubline(_ duel: Duel) -> String? {
        guard duel.result == .challenger else { return nil }
        return duel.lapsed && !duel.hasStarted(duel.defenderID)
            ? String(localized: "the defence didn't show up", comment: "Objection! duel: under the SUSTAINED stamp when the payer never answered. Lower case.")
            : String(localized: "but you're still paying", comment: "Objection! duel: under the SUSTAINED stamp: the bill doesn't change. Lower case.")
    }

    /// "2/3 · 14.2 s".
    static func score(_ score: DuelScore) -> String {
        String(localized: "\(score.correct)/\(Duel.questionCount) · \(score.formattedTime)", comment: "Objection! duel: a player's score; right answers out of the questions, then their total time.")
    }

    /// The letter before a choice: A, B, C, D.
    static func letter(_ index: Int) -> String {
        ["A", "B", "C", "D"][min(max(index, 0), 3)]
    }
}
