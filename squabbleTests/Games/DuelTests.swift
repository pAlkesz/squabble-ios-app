import Foundation
import Testing
@testable import squabble

struct DuelTests {
    private let group = SquabbleGroup(
        id: "g", name: "Flat", currencyCode: "EUR", createdBy: "anna",
        memberIds: ["anna", "bela", "cili"],
        members: [
            "anna": GroupMember(profile: GroupTestData.profile("anna")),
            "bela": GroupMember(profile: GroupTestData.profile("bela")),
            "cili": GroupMember(profile: GroupTestData.profile("cili")),
        ]
    )

    private func bill(shares: [String: Int64] = ["anna": 1000, "bela": 2000], deleted: Bool = false) -> Bill {
        Bill(
            id: "b", title: "Pizza", date: CalendarDay(.now), currencyCode: "EUR", totalMinor: 3000, paidBy: "anna",
            split: .exactly, shares: shares, createdBy: "anna", createdAt: .now, updatedBy: "anna", updatedAt: .now,
            deletedAt: deleted ? .now : nil
        )
    }

    private func duel(status: Duel.Status = .open, challenger: String = "bela", moved: [String] = ["bela"], round: Int = 1) -> Duel {
        Duel(
            id: "d", billID: "b", billTitle: "Pizza", challengerID: challenger, defenderID: "anna", status: status,
            round: round, moved: moved, revealed: []
        )
    }

    @Test func onlySomeoneWithAShareObjectsToThePayer() {
        #expect(Objection.canObject(to: bill(), as: "bela", in: group, duels: []))
        #expect(!Objection.canObject(to: bill(), as: "cili", in: group, duels: []))
        #expect(!Objection.canObject(to: bill(), as: "anna", in: group, duels: []))
        #expect(!Objection.canObject(to: bill(deleted: true), as: "bela", in: group, duels: []))
    }

    @Test func oneOpenObjectionPerBillAndOncePerMember() {
        let both = bill(shares: ["anna": 1000, "bela": 1000, "cili": 1000])
        #expect(!Objection.canObject(to: both, as: "cili", in: group, duels: [duel()]))
        #expect(!Objection.canObject(to: both, as: "bela", in: group, duels: [duel(status: .decided)]))
        #expect(Objection.canObject(to: both, as: "cili", in: group, duels: [duel(status: .decided)]))
    }

    @Test func turnsFollowWhoHasMoved() {
        let open = duel()
        #expect(open.awaitsMove(from: "anna"))
        #expect(!open.awaitsMove(from: "bela"))
        #expect(!open.awaitsMove(from: "cili"))
        #expect(open.canDecline("anna"))
        #expect(open.canWithdraw("bela"))
        let answered = duel(moved: ["anna"], round: 2)
        #expect(!answered.canDecline("anna"))
        #expect(!answered.canWithdraw("bela"))
    }

    @Test func aDeletedBillOrADepartedPlayerCancelsAtOnce() {
        #expect(duel().status(bill: bill(deleted: true), in: group) == .cancelled)
        #expect(duel().effectiveCancelReason(bill: bill(deleted: true), in: group) == .billDeleted)
        var left = group
        left.memberIds = ["anna", "cili"]
        #expect(duel().status(bill: bill(), in: left) == .cancelled)
        #expect(duel().effectiveCancelReason(bill: bill(), in: left) == .playerGone)
        #expect(duel().status(bill: bill(), in: group) == .open)
    }

    @Test func readsADecidedDuelAndSkipsUnknownOnes() throws {
        let read = try #require(Duel(id: "d", firestoreData: [
            "kind": "objection", "billId": "b", "billTitle": "Pizza", "challengerId": "bela", "defenderId": "anna",
            "status": "decided", "round": 1, "moved": [String](), "result": "defender",
            "revealed": [["round": 1, "challenger": "rock", "defender": "paper"]],
        ]))
        #expect(read.winner == "anna")
        #expect(read.revealed == [Duel.Round(round: 1, challenger: .rock, defender: .paper)])
        #expect(Duel(id: "d", firestoreData: ["kind": "trivia", "billId": "b", "challengerId": "a", "defenderId": "b", "status": "open"]) == nil)
        #expect(Duel(id: "d", firestoreData: ["kind": "objection", "billId": "b", "challengerId": "a", "defenderId": "b", "status": "appealed"]) == nil)
    }

    @Test func duelsRunWithTheirChallengersMessages() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var open = duel()
        open.createdAt = now + 1
        let rows = ChatTimeline.rows(for: [
            .message(ChatMessage(id: "1", authorID: "bela", createdAt: now, text: "No way")),
            .duel(open),
        ], now: now)
        #expect(rows.contains { if case .duel(_, let starts, _) = $0 { !starts } else { false } })
    }
}
