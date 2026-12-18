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

    private func bill(_ id: String = "b", shares: [String: Int64] = ["anna": 1000, "bela": 2000], deleted: Bool = false, open: Bool = false, claims: BillClaims.Claims = [:], createdAt: Date = .now) -> Bill {
        var bill = Bill(
            id: id, title: "Pizza", date: CalendarDay(.now), currencyCode: "EUR", totalMinor: 3000, paidBy: "anna",
            split: .exactly, shares: shares, createdBy: "anna", createdAt: createdAt, updatedBy: "anna", updatedAt: createdAt,
            deletedAt: deleted ? .now : nil
        )
        bill.isOpen = open
        bill.claims = claims
        return bill
    }

    private func duel(_ id: String = "d", status: Duel.Status = .open, challenger: String = "bela", progress: [String: Int] = ["bela": 1, "anna": 0]) -> Duel {
        Duel(id: id, billID: "b", billTitle: "Pizza", challengerID: challenger, defenderID: "anna", status: status, progress: progress)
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

    @Test func playersPlayUntilTheyveBeenAskedAllThree() {
        let open = duel()
        #expect(open.awaitsPlay(from: "anna"))
        #expect(open.awaitsPlay(from: "bela"))
        #expect(!open.awaitsPlay(from: "cili"))
        #expect(!duel(progress: ["bela": 3]).awaitsPlay(from: "bela"))
    }

    @Test func declineAndWithdrawOnlyBeforeThePayerStarts() {
        #expect(duel().canDecline("anna"))
        #expect(duel().canWithdraw("bela"))
        let started = duel(progress: ["bela": 3, "anna": 1])
        #expect(!started.canDecline("anna"))
        #expect(!started.canWithdraw("bela"))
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
        let question: [String: Any] = [
            "id": "q1", "correct": 2,
            "en": ["question": "Q?", "choices": ["a", "b", "c", "d"]],
            "hu": ["question": "K?", "choices": ["á", "b", "c", "d"]],
        ]
        let read = try #require(Duel(id: "d", firestoreData: [
            "kind": "objection", "game": "trivia", "billId": "b", "billTitle": "Pizza", "challengerId": "bela", "defenderId": "anna",
            "status": "decided", "progress": ["bela": 3, "anna": 3], "result": "defender", "seenBy": ["anna"],
            "revealed": [
                "questions": [question],
                "answers": ["bela": [["choice": 1, "correct": false, "ms": 4000]], "anna": [["choice": NSNull(), "correct": false, "ms": 20000]]],
                "scores": ["bela": ["correct": 1, "ms": 30000], "anna": ["correct": 2, "ms": 25000]],
            ],
        ]))
        #expect(read.winner == "anna")
        #expect(read.progress == ["bela": 3, "anna": 3])
        #expect(read.reveal?.questions.first?.text(in: "hu")?.question == "K?")
        #expect(read.reveal?.questions.first?.text(in: "de")?.question == "Q?")
        #expect(read.reveal?.answers["anna"]?.first?.choice == nil)
        #expect(read.reveal?.scores["anna"] == DuelScore(correct: 2, milliseconds: 25000))
        // Rock-paper-scissors duels from before trivia are left out.
        #expect(Duel(id: "d", firestoreData: ["kind": "objection", "billId": "b", "challengerId": "a", "defenderId": "b", "status": "open"]) == nil)
        #expect(Duel(id: "d", firestoreData: ["kind": "objection", "game": "trivia", "billId": "b", "challengerId": "a", "defenderId": "b", "status": "appealed"]) == nil)
    }

    @Test func aVerdictIsNewsToItsPlayersForAWeek() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var decided = duel(status: .decided)
        decided.decidedAt = now - 60
        decided.seenBy = ["bela"]
        #expect(decided.hasUnseenVerdict(for: "anna", now: now))
        #expect(!decided.hasUnseenVerdict(for: "bela", now: now))
        #expect(!decided.hasUnseenVerdict(for: "cili", now: now))
        #expect(!decided.hasUnseenVerdict(for: "anna", now: now + 8 * 24 * 3600))
    }

    @Test func dontThinkSoObjects() {
        for reply in ["Don't think so", "dont think so!!", "Don’t thing so", "I don't think so", "i dont think so.", "Nem hinném", "nem hinnem", "Nem hiszem", "  DON'T THINK SO 🙄"] {
            #expect(ObjectionPhrase.matches(reply), "\(reply)")
        }
        for reply in ["I think so", "nem tudom", "I don't think so, it was €5", "Don't", "", "think so"] {
            #expect(!ObjectionPhrase.matches(reply), "\(reply)")
        }
    }

    @Test func waitingOnYouPutsTheClockFirst() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var move = duel("move", progress: ["bela": 3, "anna": 0])
        move.expiresAt = now + 3600
        var verdict = duel("verdict", status: .decided)
        verdict.decidedAt = now - 60
        let openBill = bill("open", open: true, claims: ["bela": []], createdAt: now - 100)
        let items = WaitingOnYou.items(for: "anna", duels: [verdict, move], openBills: [openBill], group: group, bill: { _ in bill() }, now: now)
        #expect(items.map(\.id) == ["move-move", "claims-open", "verdict-verdict"])
        // Béla answered the bill and finished his quiz: only the verdict is left for him.
        let bela = WaitingOnYou.items(for: "bela", duels: [verdict, move], openBills: [openBill], group: group, bill: { _ in bill() }, now: now)
        #expect(bela.map(\.id) == ["verdict-verdict"])
        #expect(WaitingOnYou.items(for: "cili", duels: [verdict, move], openBills: [], group: group, bill: { _ in bill() }, now: now).isEmpty)
    }
}
