import Foundation

/// The lines an Objection! duel shows, in the reader's language (docs/specs/games.md).
enum DuelText {
    static var pill: String {
        String(localized: "Objection!", comment: "Objection! duel: the pill on a duel in the chat, and the duel sheet's title.")
    }

    /// "Béla objects to “Pizza”".
    static func headline(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.challengerID == me {
            return String(localized: "You object to “\(duel.billTitle)”", comment: "Objection! duel: the user challenged a bill; its title.")
        }
        let name = BillText.name(of: duel.challengerID, in: group)
        return String(localized: "\(name) objects to “\(duel.billTitle)”", comment: "Objection! duel: someone challenged a bill; their name, then its title.")
    }

    /// Where the duel stands, for everyone watching and for the players.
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
        let tie = duel.round > 1
            ? String(localized: "Round \(duel.round) of \(Duel.maxRounds): it was a tie. ", comment: "Objection! duel: before the state line once a round was tied; the round, then the most there can be. Ends with a space.")
            : ""
        if duel.awaitsMove(from: me) {
            return tie + (duel.defenderID == me && duel.round == 1
                ? String(localized: "Your move. Or decline, if you dare.", comment: "Objection! duel: the bill's payer still has to answer.")
                : String(localized: "Your move.", comment: "Objection! duel: the user still has to play this round."))
        }
        let waitingFor = duel.moved.contains(duel.challengerID) ? duel.defenderID : duel.challengerID
        if duel.isPlayer(me) {
            return tie + String(localized: "You've played. Waiting for \(BillText.name(of: waitingFor, in: group)).", comment: "Objection! duel: the user moved, the other player hasn't; their name.")
        }
        return tie + String(localized: "Waiting for \(BillText.name(of: waitingFor, in: group)).", comment: "Objection! duel: someone else's duel, waiting on a player; their name.")
    }

    /// Under the stamp: who won, in a sentence.
    static func verdictLine(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        if duel.result == .draw {
            return duel.lapsed
                ? String(localized: "Nobody showed up. The bill stands.", comment: "Objection! duel: a round ran out with neither player moving.")
                : String(localized: "Three ties. The bill stands, and so does the grudge.", comment: "Objection! duel: three tied rounds.")
        }
        guard let winner = duel.winner else { return "" }
        if duel.lapsed {
            let noShow = BillText.name(of: duel.opponent(of: winner), in: group, me: me)
            return String(localized: "\(noShow) didn't show up. The bill stands anyway.", comment: "Objection! duel: a round ran out; the name of whoever didn't move (or You).")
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
        return duel.lapsed
            ? String(localized: "the defence didn't show up", comment: "Objection! duel: under the SUSTAINED stamp when the payer never answered. Lower case.")
            : String(localized: "but you're still paying", comment: "Objection! duel: under the SUSTAINED stamp: the bill doesn't change. Lower case.")
    }

    /// "Béla vs Anna", for VoiceOver.
    static func players(_ duel: Duel, in group: SquabbleGroup, me: String?) -> String {
        String(
            localized: "\(BillText.name(of: duel.challengerID, in: group, me: me)) versus \(BillText.nameInPhrase(of: duel.defenderID, in: group, me: me))",
            comment: "Objection! duel: VoiceOver label of the two players' avatars; the challenger, then the payer."
        )
    }
}
