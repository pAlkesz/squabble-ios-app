import FactoryKit
import Foundation
import Testing
@testable import squabble

extension SharedContainerTests {
    @MainActor
    @Suite
    struct SquabbleTransactionsTests {
        private let bills = FakeBillRepository()
        private let settlements = FakeSettlementRepository()
        private let reminders = FakeReminderRepository()

        init() {
            Container.shared.billRepository.register { [bills] in bills }
            Container.shared.settlementRepository.register { [settlements] in settlements }
            Container.shared.reminderRepository.register { [reminders] in reminders }
        }

        private func at(_ minutes: Double) -> Date {
            Date(timeIntervalSince1970: 1_790_000_000 + minutes * 60)
        }

        private func bill(_ id: String, _ minutes: Double, deleted: Bool = false) -> Bill {
            Bill(
                id: id, title: id, date: CalendarDay(at(minutes)), currencyCode: "EUR", totalMinor: 100, paidBy: "anna",
                split: .equally, shares: ["anna": 100], createdBy: "anna", createdAt: at(minutes), updatedBy: "anna",
                updatedAt: at(minutes), deletedAt: deleted ? at(minutes) : nil
            )
        }

        private func settlement(_ id: String, _ minutes: Double) -> Settlement {
            var settlement = Settlement(
                id: id, from: "bela", to: "anna", amountMinor: 50, currencyCode: "EUR",
                date: CalendarDay(at(minutes)), createdBy: "bela", updatedBy: "bela"
            )
            settlement.createdAt = at(minutes)
            return settlement
        }

        @Test func mergesNewestFirstWithoutDeletedOnes() async {
            bills.latest = [FeedPage(items: [bill("b1", 1), bill("b2", 3), bill("gone", 4, deleted: true)], isFull: false, isFromCache: false)]
            settlements.latest = [FeedPage(items: [settlement("s1", 2), settlement("s2", 5)], isFull: false, isFromCache: false)]
            let transactions = SquabbleTransactions(groupID: "g")
            await transactions.observe()

            #expect(transactions.all.map(\.id) == ["s2", "b2", "s1", "b1"])
            #expect(transactions.latest.map(\.id) == ["s2", "b2", "s1"])
            #expect(transactions.hasMoreThanShown)
            #expect(!transactions.hasMore)
        }

        /// A full page of bills stops at its oldest; a payment older than that may have bills
        /// between it and the page that aren't loaded yet, so it waits for the next page.
        @Test func aFullPageHidesWhatMightBeOutOfOrder() async {
            bills.latest = [FeedPage(items: [bill("b1", 10), bill("b2", 20)], isFull: true, isFromCache: false)]
            settlements.latest = [FeedPage(items: [settlement("s1", 5), settlement("s2", 15)], isFull: false, isFromCache: false)]
            let transactions = SquabbleTransactions(groupID: "g")
            await transactions.observe()

            #expect(transactions.all.map(\.id) == ["b2", "s2", "b1"])
            #expect(transactions.hasMore)
            let limit = transactions.limit
            transactions.loadMore()
            #expect(transactions.limit == limit + SquabbleTransactions.pageSize)
        }

        @Test func remindingSendsANudgeToTheDebtor() async {
            let transactions = SquabbleTransactions(groupID: "g")
            await transactions.remind("bela", of: Money(minorUnits: 1200, currencyCode: "EUR"), by: "anna")

            let sent = try? #require(reminders.added.first)
            #expect(sent?.to == "bela")
            #expect(sent?.createdBy == "anna")
            #expect(sent?.amountMinor == 1200)
            #expect(sent?.level == 0)
        }
    }
}
