import Foundation
import Testing
@testable import squabble

/// Anna is the user; Béla owes her, or did.
struct PaymentHabitTests {
    private func nudge(at seconds: TimeInterval, level: Int = 0, from sender: String = "anna", to debtor: String = "bela") -> Reminder {
        Reminder(
            id: "r\(seconds)", to: debtor, amountMinor: 500, currencyCode: "EUR", level: level,
            createdBy: sender, createdAt: Date(timeIntervalSince1970: seconds)
        )
    }

    private func payment(at seconds: TimeInterval, from: String = "bela", to: String = "anna", deleted: Bool = false) -> Settlement {
        let date = Date(timeIntervalSince1970: seconds)
        return Settlement(
            id: "s\(seconds)", from: from, to: to, amountMinor: 500, currencyCode: "EUR", date: CalendarDay(date),
            createdBy: from, createdAt: date, updatedBy: from, updatedAt: date, deletedAt: deleted ? date : nil
        )
    }

    private func habit(_ records: PaymentHabit.Record...) -> PaymentHabit? {
        PaymentHabit(records: records, uid: "anna", personID: "bela")
    }

    @Test func nothingToGoOnIsNoLabel() {
        #expect(habit() == nil)
        #expect(habit(.init(settlements: [], reminders: [nudge(at: 1)])) == nil)
        // The user paying them says nothing about how they pay.
        #expect(habit(.init(settlements: [payment(at: 1, from: "anna", to: "bela")], reminders: [])) == nil)
    }

    @Test func payingUnaskedPaysBeforeYouAsk() {
        #expect(habit(.init(settlements: [payment(at: 1), payment(at: 2)], reminders: [])) == .paysBeforeAsked)
    }

    @Test func aNudgeOrTwoIsFashionablyLate() {
        let record = PaymentHabit.Record(
            settlements: [payment(at: 3), payment(at: 6)],
            reminders: [nudge(at: 1), nudge(at: 2, level: 1), nudge(at: 4)]
        )
        #expect(habit(record) == .fashionablyLate)
    }

    @Test func threeNudgesAPaymentIsChronic() {
        let record = PaymentHabit.Record(
            settlements: [payment(at: 4)],
            reminders: [nudge(at: 1), nudge(at: 2, level: 1), nudge(at: 3, level: 2)]
        )
        #expect(habit(record) == .chronic)
    }

    @Test func stillOwingAfterThePettiestIsChronicWhateverCameBefore() {
        let record = PaymentHabit.Record(
            settlements: [payment(at: 1), payment(at: 2)],
            reminders: [nudge(at: 3, level: Reminder.maxLevel)],
            owedMinor: 500
        )
        #expect(habit(record) == .chronic)
        // Paid off since: it no longer counts against them.
        var settled = record
        settled.owedMinor = 0
        #expect(habit(settled) == .paysBeforeAsked)
    }

    @Test func onlyTheUsersNudgesToThemCountAndDeletedPaymentsDont() {
        let record = PaymentHabit.Record(
            settlements: [payment(at: 2, deleted: true), payment(at: 5)],
            reminders: [nudge(at: 1, from: "cili"), nudge(at: 3, from: "bela", to: "anna")]
        )
        #expect(habit(record) == .paysBeforeAsked)
    }

    @Test func squabblesAreTalliedApartThenAveraged() {
        let prompt = PaymentHabit.Record(settlements: [payment(at: 1)], reminders: [])
        let late = PaymentHabit.Record(settlements: [payment(at: 3)], reminders: [nudge(at: 1), nudge(at: 2, level: 1)])
        // 0 and 2 nudges: one on average.
        #expect(habit(prompt, late) == .fashionablyLate)
    }

    @MainActor
    @Test func aDuoIsNamedByFirstNames() {
        #expect(PersonPageView.duoName("Emma Example", "Anna Example") == "Emma & Anna")
        #expect(PersonPageView.duoName("Cher", "Béla") == "Cher & Béla")
    }
}
