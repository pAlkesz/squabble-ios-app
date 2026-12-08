import Foundation

/// How a person pays the user back, judged by the nudges it took (docs/specs/people.md, "Status
/// label"): every payment they made the user, and how many reminders the user had sent them in
/// that squabble since the two last settled. Unpaid nudges count too: still owing after the
/// pettiest one is chronic whatever came before.
nonisolated enum PaymentHabit: Equatable, Sendable {
    /// Paid without being nudged, as a rule.
    case paysBeforeAsked
    /// Paid after a nudge or two.
    case fashionablyLate
    /// Took three or more on average, or still owes after the pettiest line.
    case chronic

    /// One squabble's payments and reminders, as loaded for the person's history.
    struct Record: Sendable {
        var settlements: [Settlement]
        var reminders: [Reminder]
        /// What the plan has them paying the user there now, in minor units; 0 when nothing.
        var owedMinor: Int64 = 0
    }

    /// Nil until there's something to go on: they've never paid the user and nothing's overdue.
    init?(records: [Record], uid: String, personID: String) {
        var nudgesPerPayment: [Int] = []
        var isOverdue = false
        for record in records {
            let tally = Self.tally(record, uid: uid, personID: personID)
            nudgesPerPayment += tally.paid
            if record.owedMinor > 0, tally.reachedPettiest { isOverdue = true }
        }
        if isOverdue {
            self = .chronic
            return
        }
        guard !nudgesPerPayment.isEmpty else { return nil }
        let mean = Double(nudgesPerPayment.reduce(0, +)) / Double(nudgesPerPayment.count)
        if mean < 0.5 {
            self = .paysBeforeAsked
        } else if mean < 3 {
            self = .fashionablyLate
        } else {
            self = .chronic
        }
    }

    /// Walks one squabble in order: each of their payments to the user takes the nudges sent
    /// since the two last settled, either way, as `Reminder.nextLevel` counts them.
    private static func tally(_ record: Record, uid: String, personID: String) -> (paid: [Int], reachedPettiest: Bool) {
        enum Event {
            case nudge(level: Int)
            case payment(toUser: Bool)
        }
        let nudges = record.reminders
            .filter { $0.createdBy == uid && $0.to == personID }
            .map { ($0.createdAt ?? .now, Event.nudge(level: $0.level)) }
        let payments = record.settlements
            .filter { !$0.isDeleted && $0.involves(uid) && $0.involves(personID) }
            .map { ($0.createdAt ?? .now, Event.payment(toUser: $0.to == uid)) }
        var paid: [Int] = []
        var sinceSettled = 0
        var reachedPettiest = false
        for (_, event) in (nudges + payments).sorted(by: { $0.0 < $1.0 }) {
            switch event {
            case .nudge(let level):
                sinceSettled += 1
                if level >= Reminder.maxLevel { reachedPettiest = true }
            case .payment(let toUser):
                if toUser { paid.append(sinceSettled) }
                sinceSettled = 0
                reachedPettiest = false
            }
        }
        return (paid, reachedPettiest)
    }
}
