import Foundation

/// The line under a squabble's name in the lists: the latest thing that happened, or, before
/// anything has, what to do first.
enum SquabbleRowSummary {
    static func text(for group: SquabbleGroup, me: String?) -> String {
        guard let activity = group.lastActivity else {
            return group.currentMembers.count > 1
                ? String(localized: "No messages yet. Say hello!", comment: "Squabble row: nothing has happened yet in a squabble with other people in it.")
                : String(localized: "Invite people to the squabble", comment: "Squabble row: the user is still alone in the squabble.")
        }
        // One line in the row, so a message's line breaks become spaces.
        let title = (activity.text ?? "").split(whereSeparator: \.isNewline).joined(separator: " ")
        if let line = moneyLine(activity, in: group, me: me) { return line }
        if activity.by == me {
            return switch activity.kind {
            case .message:
                String(localized: "You: \(title)", comment: "Squabble row: the user's own latest message.")
            case .messageDeleted:
                String(localized: "You deleted a message", comment: "Squabble row: the latest message was the user's, and they deleted it.")
            case .billAdded:
                String(localized: "You added “\(title)”", comment: "Squabble row: the user added a bill; the bill's title follows.")
            case .billEdited:
                String(localized: "You edited “\(title)”", comment: "Squabble row: the user edited a bill.")
            case .billDeleted:
                String(localized: "You deleted “\(title)”", comment: "Chat: line in place of a bill the user deleted; its title.")
            case .settlementAdded:
                String(localized: "You recorded a payment", comment: "Squabble row: the user recorded money paid back.")
            case .settlementDeleted:
                String(localized: "You deleted a payment", comment: "Squabble row: the user deleted a recorded payment.")
            case .reminderSent:
                String(localized: "You nudged \(BillText.name(of: title, in: group))", comment: "Squabble row: the user sent someone a reminder to pay; their name.")
            case .claimsNudged:
                String(localized: "You asked who had what in “\(title)”", comment: "Squabble row: the user nudged people to claim their items on an open bill; its title.")
            case .objectionRaised:
                String(localized: "You objected to “\(title)”", comment: "Squabble row: the user started an Objection! duel over a bill; its title.")
            case .objectionOverruled, .objectionSustained:
                String(localized: "You won the duel over “\(title)”", comment: "Squabble row: the user won an Objection! duel; the bill's title.")
            case .objectionHung:
                hungJury(title)
            }
        }
        let name = BillText.name(of: activity.by, in: group)
        return switch activity.kind {
        case .message:
            String(localized: "\(name): \(title)", comment: "Squabble row: someone's latest message; their name, then the message.")
        case .messageDeleted:
            String(localized: "\(name) deleted a message", comment: "Squabble row: the latest message was deleted by its author.")
        case .billAdded:
            String(localized: "\(name) added “\(title)”", comment: "Squabble row: someone added a bill; their name, then the bill's title.")
        case .billEdited:
            String(localized: "\(name) edited “\(title)”", comment: "Squabble row: someone edited a bill.")
        case .billDeleted:
            String(localized: "\(name) deleted “\(title)”", comment: "Chat: line in place of a deleted bill; who deleted it, then its title.")
        case .settlementAdded:
            String(localized: "\(name) recorded a payment", comment: "Squabble row: someone recorded money paid back; their name.")
        case .settlementDeleted:
            String(localized: "\(name) deleted a payment", comment: "Squabble row: someone deleted a recorded payment; their name.")
        case .reminderSent:
            title == me
                ? String(localized: "\(name) nudged you", comment: "Squabble row: someone sent the user a reminder to pay; their name.")
                : String(localized: "\(name) nudged \(BillText.name(of: title, in: group))", comment: "Squabble row: someone sent another member a reminder to pay; the sender's name, then the other's.")
        case .claimsNudged:
            String(localized: "\(name) wants to know what you had in “\(title)”", comment: "Squabble row: someone nudged people to claim their items on an open bill; their name, then its title.")
        case .objectionRaised:
            String(localized: "\(name) objected to “\(title)”", comment: "Squabble row: someone started an Objection! duel over a bill; their name, then its title.")
        case .objectionOverruled, .objectionSustained:
            String(localized: "\(name) won the duel over “\(title)”", comment: "Squabble row: someone won an Objection! duel; their name, then the bill's title.")
        case .objectionHung:
            hungJury(title)
        }
    }

    private static func hungJury(_ title: String) -> String {
        String(localized: "Hung jury on “\(title)”", comment: "Squabble row: an Objection! duel over a bill ended in a draw; its title.")
    }

    /// Bills and payments with their money first, so a one-line row that cuts off still shows it:
    /// "You owe 12,00 € for “Dinner”", "You got 10,00 € from Anna". Nil for anything else, and
    /// for activity from before amounts were stored, which reads as before.
    private static func moneyLine(_ activity: SquabbleActivity, in group: SquabbleGroup, me: String?) -> String? {
        guard let money = activity.money else { return nil }
        let title = activity.text ?? ""
        switch activity.kind {
        case .billAdded, .billEdited:
            let mine = me.flatMap { money.shares?[$0] } ?? 0
            if money.from == me, money.amountMinor - mine > 0 {
                let lent = Money(minorUnits: money.amountMinor - mine, currencyCode: money.currencyCode).formatted()
                return String(localized: "You lent \(lent) for “\(title)”", comment: "Squabble row: the latest bill, which the user paid; what the others owe them for it, then its title.")
            }
            if mine > 0 {
                let owed = Money(minorUnits: mine, currencyCode: money.currencyCode).formatted()
                return String(localized: "You owe \(owed) for “\(title)”", comment: "Squabble row: the latest bill, which someone else paid; the user's share, then its title.")
            }
            // A bill the user isn't on: who paid it, and its total.
            return String(
                localized: "\(BillText.name(of: money.from, in: group)) paid \(money.amount.formatted()) for “\(title)”",
                comment: "Squabble row: the latest bill, which the user isn't on; who paid, the total, then its title."
            )
        case .settlementAdded:
            guard let to = money.to else { return nil }
            let amount = money.amount.formatted()
            if money.from == me {
                return String(localized: "You paid \(amount) to \(BillText.name(of: to, in: group))", comment: "Squabble row: the user paid someone back; the amount, then their name.")
            }
            if to == me {
                return String(localized: "You got \(amount) from \(BillText.name(of: money.from, in: group))", comment: "Squabble row: someone paid the user back; the amount, then their name.")
            }
            return SettlementText.who(from: money.from, paid: to, in: group, me: me) + " · " + amount
        case .settlementDeleted:
            return SettlementText.deleted(money.amount, by: activity.by, in: group, me: me)
        default:
            return nil
        }
    }
}
