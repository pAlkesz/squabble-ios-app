import Foundation

/// A reminder's words, written on each reader's phone in their own language: the pill says how
/// many times it's been, the line gets pettier with it. Petty, never mean.
enum ReminderText {
    /// The pill on a nudge to claim items on an open bill.
    nonisolated static var claimsPill: String {
        String(localized: "Who had what?", comment: "Chat: the pill on a nudge asking people to claim their items on an open bill.")
    }

    /// Addressed to everyone who hasn't said what they had: "Anna, Béla: the receipt's waiting."
    static func claimsLine(_ reminder: Reminder, bill: Bill?, in group: SquabbleGroup) -> String {
        let people = reminder.claimNudge?.people ?? []
        let names = people.map { BillText.name(of: $0, in: group) }.formatted(.list(type: .and))
        guard let title = bill?.title else {
            return String(localized: "\(names), what did you have? The receipt won't claim itself.", comment: "Claim nudge line, when its bill isn't loaded; the names of who hasn't claimed yet.")
        }
        let lines = [
            String(localized: "\(names), what did you have in “\(title)”? The receipt won't claim itself.", comment: "Claim nudge line; the names of who hasn't claimed yet, then the bill's title."),
            String(localized: "\(names): “\(title)” is waiting. Tick what you ate, nobody's judging. (Everyone's judging.)", comment: "Claim nudge line; the names of who hasn't claimed yet, then the bill's title."),
        ]
        let pick = reminder.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return lines[pick % lines.count]
    }

    /// "Friendly reminder", up to "Final final notice".
    nonisolated static func pill(_ reminder: Reminder) -> String {
        switch reminder.level {
        case 0: String(localized: "Friendly reminder", comment: "Reminder in the chat: the pill on a first nudge to pay.")
        case 1: String(localized: "Second reminder", comment: "Reminder in the chat: the pill on a second nudge to pay.")
        case 2: String(localized: "Final notice", comment: "Reminder in the chat: the pill on a third nudge to pay.")
        default: String(localized: "Final final notice", comment: "Reminder in the chat: the pill on a fourth or later nudge to pay.")
        }
    }

    /// The cheeky line, addressed to whoever owes. Each level has a couple, picked by the
    /// reminder's id so every phone shows the same one.
    static func line(_ reminder: Reminder, in group: SquabbleGroup) -> String {
        let name = BillText.name(of: reminder.to, in: group)
        let lines: [String] = switch reminder.level {
        case 0: [
            String(localized: "\(name), just a gentle nudge.", comment: "Reminder line, first nudge; the name of who owes."),
            String(localized: "No rush, \(name). (Some rush.)", comment: "Reminder line, first nudge; the name of who owes."),
        ]
        case 1: [
            String(localized: "\(name), this won't pay itself.", comment: "Reminder line, second nudge; the name of who owes."),
            String(localized: "Still thinking about this, \(name)? Because I am.", comment: "Reminder line, second nudge; the name of who owes."),
        ]
        case 2: [
            String(localized: "\(name). We both know what you did.", comment: "Reminder line, third nudge; the name of who owes."),
            String(localized: "\(name), I've started telling people.", comment: "Reminder line, third nudge; the name of who owes."),
        ]
        default: [
            String(localized: "\(name), this debt is old enough to have a birthday.", comment: "Reminder line, fourth or later nudge; the name of who owes."),
            String(localized: "\(name), I wrote a strongly worded haiku about this.", comment: "Reminder line, fourth or later nudge; the name of who owes."),
        ]
        }
        // Not `hashValue`, which changes from launch to launch.
        let pick = reminder.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return lines[pick % lines.count]
    }

    /// "You owe Anna", "Béla owes you", "Béla owes Anna".
    static func owes(_ reminder: Reminder, in group: SquabbleGroup, me: String?) -> String {
        if reminder.to == me {
            return String(localized: "You owe \(BillText.name(of: reminder.createdBy, in: group))", comment: "Reminder in the chat: the user is the one nudged; the sender's name.")
        }
        if reminder.createdBy == me {
            return String(localized: "\(BillText.name(of: reminder.to, in: group)) owes you", comment: "Reminder in the chat: the user sent it; the name of who owes.")
        }
        return String(
            localized: "\(BillText.name(of: reminder.to, in: group)) owes \(BillText.name(of: reminder.createdBy, in: group))",
            comment: "Reminder in the chat: between two other members; who owes, then who's owed."
        )
    }
}
