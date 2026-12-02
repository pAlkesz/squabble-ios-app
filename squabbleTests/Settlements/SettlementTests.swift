import FactoryKit
import Foundation
import Testing
@testable import squabble

struct SettleUpPlanTests {
    @Test func theLargestDebtorPaysTheLargestCreditor() {
        let plan = SettleUpPlan(balances: ["anna": 6000, "bela": -4000, "cili": -1500, "dora": -500])
        #expect(plan.transfers == [
            .init(from: "bela", to: "anna", amountMinor: 4000),
            .init(from: "cili", to: "anna", amountMinor: 1500),
            .init(from: "dora", to: "anna", amountMinor: 500),
        ])
    }

    @Test func fewerPaymentsThanPairsOfDebts() {
        // Two creditors, two debtors: two payments settle it, not four.
        let plan = SettleUpPlan(balances: ["anna": 3000, "bela": 1000, "cili": -3000, "dora": -1000])
        #expect(plan.transfers == [
            .init(from: "cili", to: "anna", amountMinor: 3000),
            .init(from: "dora", to: "bela", amountMinor: 1000),
        ])
    }

    @Test func tiesGoByUidSoEveryPhoneAgrees() {
        let plan = SettleUpPlan(balances: ["bela": 500, "anna": 500, "dora": -500, "cili": -500])
        #expect(plan.transfers == [
            .init(from: "cili", to: "anna", amountMinor: 500),
            .init(from: "dora", to: "bela", amountMinor: 500),
        ])
    }

    @Test func everyTransferTogetherBringsEveryoneToZero() {
        let balances: [String: Int64] = ["a": 1234, "b": -777, "c": 99, "d": -556, "e": 0]
        var left = balances
        for transfer in SettleUpPlan(balances: balances).transfers {
            left[transfer.from, default: 0] += transfer.amountMinor
            left[transfer.to, default: 0] -= transfer.amountMinor
        }
        #expect(left.values.allSatisfy { $0 == 0 })
    }

    @Test func balancesThatDontAddUpSettleWhatTheyCan() {
        #expect(SettleUpPlan(balances: ["anna": 1000, "bela": -400]).transfers == [.init(from: "bela", to: "anna", amountMinor: 400)])
        #expect(SettleUpPlan(balances: [:]).transfers.isEmpty)
    }

    @Test func theUsersSideOfThePlan() {
        let plan = SettleUpPlan(balances: ["anna": 3000, "bela": -1000, "pal": -2000])
        #expect(plan.transfers(involving: "pal").paying == [.init(from: "pal", to: "anna", amountMinor: 2000)])
        #expect(plan.transfers(involving: "anna").receiving.count == 2)
        #expect(plan.transfers(involving: "cili").paying.isEmpty)
    }

    @Test func payingMoreThanSettlesItIsFlagged() {
        let balances: [String: Int64] = ["anna": 3000, "pal": -2000, "bela": -1000]
        #expect(!SettleUpPlan.overshoots(paying: 2000, from: "pal", to: "anna", balances: balances))
        #expect(!SettleUpPlan.overshoots(paying: 500, from: "pal", to: "anna", balances: balances))
        // Pal would be owed.
        #expect(SettleUpPlan.overshoots(paying: 2500, from: "pal", to: "anna", balances: balances))
        // Bela would owe: he isn't owed anything.
        #expect(SettleUpPlan.overshoots(paying: 100, from: "pal", to: "bela", balances: balances))
    }
}

struct SettlementMappingTests {
    @Test func roundTripsThroughFirestoreData() throws {
        let settlement = Settlement(
            id: "s1", from: "pal", to: "anna", amountMinor: 6250, currencyCode: "EUR",
            date: try #require(CalendarDay(rawValue: "2026-12-01")), createdBy: "pal", updatedBy: "pal"
        )
        var data = settlement.firestoreData
        #expect(data["amountMinor"] as? Int64 == 6250)
        #expect(data["date"] as? String == "2026-12-01")
        #expect(data["createdAt"] == nil)
        data["reactions"] = ["anna": "🎉", "bela": 3]
        let read = try #require(Settlement(id: "s1", firestoreData: data))
        #expect(read.from == "pal" && read.to == "anna")
        #expect(read.amount == Money(minorUnits: 6250, currencyCode: "EUR"))
        #expect(read.reactions == ["anna": "🎉"])
    }

    @Test func somethingUnreadableIsSkipped() {
        #expect(Settlement(id: "s", firestoreData: ["from": "pal", "to": "anna"]) == nil)
    }
}

struct SettlementTimelineTests {
    private func settlement(_ id: String, by uid: String, at seconds: Double, deleted: Bool = false) -> Settlement {
        let date = Date(timeIntervalSince1970: seconds)
        return Settlement(
            id: id, from: uid, to: "anna", amountMinor: 100, currencyCode: "EUR", date: CalendarDay(date),
            createdBy: uid, createdAt: date, updatedBy: uid, updatedAt: date, deletedAt: deleted ? date : nil
        )
    }

    @Test func paymentsMergeByTimeAndShareRuns() {
        var messages = PagedFeed<ChatMessage>(), settlements = PagedFeed<Settlement>()
        messages.show(latest: FeedPage(
            items: [ChatMessage(id: "m1", authorID: "pal", createdAt: Date(timeIntervalSince1970: 1), text: "Sent it")],
            isFull: false, isFromCache: false
        ))
        settlements.show(latest: FeedPage(items: [settlement("s2", by: "pal", at: 2), settlement("gone", by: "pal", at: 3, deleted: true)], isFull: false, isFromCache: false))
        let entries = ChatEntry.merged(messages, PagedFeed(), settlements)
        #expect(entries.map(\.id) == ["m1", "s2", "gone"])
        let runs = ChatTimeline.rows(for: entries, now: Date(timeIntervalSince1970: 10)).compactMap { row -> String? in
            switch row {
            case .settlement(let settlement, let starts, let ends): "\(settlement.id)\(starts ? "s" : "")\(ends ? "e" : "")"
            default: nil
            }
        }
        // The payment continues the message's run; a deleted one stands alone.
        #expect(runs == ["s2e", "gonese"])
    }
}

@MainActor
@Suite(.serialized)
struct SettlementStoreTests {
    private let settlements = FakeSettlementRepository()

    init() {
        Container.shared.chatRepository.register { FakeChatRepository() }
        Container.shared.billRepository.register { FakeBillRepository() }
        Container.shared.settlementRepository.register { [settlements] in settlements }
        Container.shared.reminderRepository.register { FakeReminderRepository() }
        Container.shared.chatOutbox.register { ChatOutbox() }
    }

    @Test func recordsTodayInTheGivenCurrency() {
        let store = ChatStore(groupID: "g1")
        store.recordSettlement(from: "pal", to: "anna", amount: Money(minorUnits: 6250, currencyCode: "EUR"), by: "pal")
        let added = settlements.added.first
        #expect(added?.from == "pal" && added?.to == "anna" && added?.createdBy == "pal")
        #expect(added?.amountMinor == 6250 && added?.currencyCode == "EUR")
        #expect(added?.date == CalendarDay(.now))
    }
}

struct PaymentLinkAmountTests {
    private let money = Money(minorUnits: 123456, currencyCode: "EUR")

    @Test func payPalTakesTheAmountInItsPath() throws {
        let link = try PaymentLink(provider: .paypal, input: "pal")
        #expect(link.url(paying: money)?.absoluteString == "https://paypal.me/pal/1234.56EUR")
    }

    @Test func wiseTakesItAsQueryParameters() throws {
        let link = try PaymentLink(provider: .wise, input: "pal")
        #expect(link.url(paying: money)?.absoluteString == "https://wise.com/pay/me/pal?currency=EUR&amount=1234.56")
    }

    @Test func revolutAndNoAmountOpenPlain() throws {
        let link = try PaymentLink(provider: .revolut, input: "pal")
        #expect(link.url(paying: money)?.absoluteString == "https://revolut.me/pal")
        #expect(try PaymentLink(provider: .paypal, input: "pal").url(paying: nil)?.absoluteString == "https://paypal.me/pal")
    }

    @Test func wholeForintsHaveNoDecimals() {
        #expect(Money(minorUnits: 150000, currencyCode: "HUF").plainDecimal == "150000")
    }
}
