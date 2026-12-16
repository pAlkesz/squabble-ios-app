import FactoryKit
import Foundation
import Testing
@testable import squabble

struct ReminderTests {
    private func reminder(_ id: String, from sender: String = "anna", to debtor: String = "bela", at seconds: TimeInterval) -> Reminder {
        Reminder(
            id: id, to: debtor, amountMinor: 500, currencyCode: "EUR", level: 0,
            createdBy: sender, createdAt: Date(timeIntervalSince1970: seconds)
        )
    }

    private func settlement(at seconds: TimeInterval, deleted: Bool = false) -> Settlement {
        let date = Date(timeIntervalSince1970: seconds)
        return Settlement(
            id: "s", from: "bela", to: "anna", amountMinor: 100, currencyCode: "EUR", date: CalendarDay(date),
            createdBy: "bela", createdAt: date, updatedBy: "bela", updatedAt: date, deletedAt: deleted ? date : nil
        )
    }

    @Test func escalatesWithEachNudgeAndStopsAtThePettiest() {
        #expect(Reminder.nextLevel(from: "anna", to: "bela", reminders: [], settlements: []) == 0)
        let two = [reminder("1", at: 1), reminder("2", at: 2)]
        #expect(Reminder.nextLevel(from: "anna", to: "bela", reminders: two, settlements: []) == 2)
        let many = (1...6).map { reminder("\($0)", at: TimeInterval($0)) }
        #expect(Reminder.nextLevel(from: "anna", to: "bela", reminders: many, settlements: []) == Reminder.maxLevel)
    }

    @Test func countsOnlyTheSendersNudgesToThatPerson() {
        let others = [reminder("1", from: "cili", at: 1), reminder("2", to: "cili", at: 2)]
        #expect(Reminder.nextLevel(from: "anna", to: "bela", reminders: others, settlements: []) == 0)
    }

    @Test func aPaymentBetweenThemStartsOver() {
        let earlier = [reminder("1", at: 1), reminder("2", at: 2), reminder("3", at: 5)]
        #expect(Reminder.nextLevel(from: "anna", to: "bela", reminders: earlier, settlements: [settlement(at: 3)]) == 1)
        // A deleted payment didn't happen.
        #expect(Reminder.nextLevel(from: "anna", to: "bela", reminders: earlier, settlements: [settlement(at: 3, deleted: true)]) == 3)
    }

    @MainActor @Test func everyPhoneShowsTheSameLine() {
        let group = SquabbleGroup(id: "g", name: "g", currencyCode: "EUR", createdBy: "anna", memberIds: ["anna", "bela"], members: [:])
        let first = reminder("abc", at: 1)
        #expect(ReminderText.line(first, in: group) == ReminderText.line(first, in: group))
        var petty = first
        petty.level = 3
        #expect(ReminderText.pill(petty) == String(localized: "Final final notice"))
    }
}

extension SharedContainerTests {
    @MainActor
    @Suite
    struct ReminderStoreTests {
        private let reminders = FakeReminderRepository()

        init() {
            Container.shared.chatRepository.register { FakeChatRepository() }
            Container.shared.billRepository.register { FakeBillRepository() }
            Container.shared.settlementRepository.register { FakeSettlementRepository() }
            Container.shared.reminderRepository.register { [reminders] in reminders }
            Container.shared.duelRepository.register { FakeDuelRepository() }
            Container.shared.chatOutbox.register { ChatOutbox() }
        }

        @Test func remindsWithTheNextLevel() async {
            reminders.latest = [FeedPage(items: [
                Reminder(id: "old", to: "bela", amountMinor: 500, currencyCode: "EUR", level: 0, createdBy: "anna", createdAt: Date(timeIntervalSince1970: 1)),
            ], isFull: false, isFromCache: false)]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            store.remind("bela", of: Money(minorUnits: 500, currencyCode: "EUR"), by: "anna")
            #expect(reminders.added.count == 1)
            #expect(reminders.added.first?.level == 1)
            #expect(reminders.added.first?.to == "bela")
            #expect(reminders.added.first?.amountMinor == 500)
        }
    }
}
