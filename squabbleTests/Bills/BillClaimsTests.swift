import Foundation
import Testing
@testable import squabble

/// The same vectors as `functions/test/claims.test.mjs`: the app and the server must agree on an
/// open bill's shares (docs/specs/claiming.md).
struct BillClaimsTests {
    private let group = SquabbleGroup(
        id: "g", name: "Flat", currencyCode: "EUR", createdBy: "anna",
        memberIds: ["anna", "bela", "cili"],
        members: Dictionary(uniqueKeysWithValues: ["anna", "bela", "cili"].map { ($0, GroupMember(profile: GroupTestData.profile($0))) })
    )

    private func item(_ id: String, _ amount: Int64) -> BillItem {
        BillItem(id: id, name: id, amountMinor: amount, sharedBy: [])
    }

    private func shares(_ id: String, _ total: Int64, _ items: [BillItem], _ claims: BillClaims.Claims) -> [String: Int64]? {
        BillClaims.shares(billID: id, totalMinor: total, items: items, claims: claims, paidBy: "anna")
    }

    @Test func eachItemGoesToWhoeverClaimedIt() {
        #expect(shares("dinner", 4400, [item("a", 3000), item("b", 1000)], ["anna": ["a"], "bela": ["b"]]) == ["anna": 3300, "bela": 1100])
    }

    @Test func unclaimedItemsStayOnThePayer() {
        #expect(shares("dinner", 5000, [item("a", 3000), item("b", 1000), item("c", 600)], ["bela": ["b"]]) == ["anna": 3913, "bela": 1087])
    }

    @Test func leftoverCentsRotateByBillAsOnTheServer() {
        let claims: BillClaims.Claims = ["anna": ["a"], "bela": ["a"], "cili": ["a"]]
        #expect(shares("x", 1000, [item("a", 1000)], claims) == ["cili": 334, "anna": 333, "bela": 333])
        #expect(shares("y", 1000, [item("a", 1000)], claims) == ["bela": 334, "cili": 333, "anna": 333])
    }

    @Test func claimsOfUnknownItemsAreIgnored() {
        #expect(shares("x", 1000, [item("a", 700), item("b", 200)], ["bela": ["zzz", "b"]]) == ["anna": 778, "bela": 222])
    }

    @Test func aDiscountLineComesOffWhoeverClaimedIt() {
        #expect(shares("x", 900, [item("a", 1000), item("b", -100)], ["bela": ["a"], "cili": ["a", "b"]]) == ["bela": 500, "cili": 400])
    }

    @Test func sharesAlwaysAddUp() throws {
        let items = (0..<7).map { item("i\($0)", Int64(97 + $0 * 13)) }
        for count in 0...items.count {
            let claims: BillClaims.Claims = ["bela": Set(items.prefix(count).map(\.id)), "cili": Set(items.suffix(2).map(\.id))]
            let result = try #require(shares("bill\(count)", 1999, items, claims))
            #expect(result.values.reduce(0, +) == 1999)
        }
    }

    @Test func postingOpenKeepsTicksAsClaims() throws {
        var draft = BillDraft(newBillIn: group, by: "anna", id: "dinner")
        draft.apply(ScannedReceipt(title: "Pub", total: Money(minorUnits: 4400, currencyCode: "EUR"), items: [item("a", 3000), item("b", 1000)]))
        #expect(draft.canPostOpen)
        #expect(draft.claimingShares == ["anna": 4400])
        draft.toggle("bela", onItem: "b")
        let bill = try #require(draft.makeOpenBill(by: "anna"))
        #expect(bill.isOpen)
        #expect(bill.claims == ["bela": ["b"]])
        #expect(bill.items.allSatisfy { $0.sharedBy.isEmpty })
        #expect(bill.shares == ["anna": 3300, "bela": 1100])
        #expect(bill.claimedItemCount == 1)
        #expect(bill.unanswered(in: group) == ["anna", "cili"])
    }

    @Test func anOpenBillRoundTripsAndWorksOutItsOwnShares() throws {
        var draft = BillDraft(newBillIn: group, by: "anna", id: "dinner")
        draft.apply(ScannedReceipt(title: "Pub", total: Money(minorUnits: 4400, currencyCode: "EUR"), items: [item("a", 3000), item("b", 1000)]))
        let bill = try #require(draft.makeOpenBill(by: "anna"))
        var data = bill.firestoreData
        #expect(data["open"] as? Bool == true)
        // A claim that hasn't reached the server yet: the stored shares are stale.
        data["claims"] = ["bela": ["b"], "cili": [String]()]
        let read = try #require(Bill(id: "dinner", firestoreData: data))
        #expect(read.isOpen)
        #expect(read.claims == ["bela": ["b"], "cili": []])
        #expect(read.shares == ["anna": 3300, "bela": 1100])
        #expect(read.unanswered(in: group) == ["anna"])
        #expect(Bill(id: "dinner", firestoreData: bill.editableFirestoreData.merging(["createdBy": "anna"]) { $1 })?.isOpen == false)
    }

    @Test func aClaimNudgeRoundTrips() throws {
        let nudge = Reminder.claims(id: "n", billID: "dinner", people: ["bela", "cili"], by: "anna")
        let read = try #require(Reminder(id: "n", firestoreData: nudge.firestoreData))
        #expect(read.claimNudge == Reminder.ClaimNudge(billID: "dinner", people: ["bela", "cili"]))
        #expect(read.to.isEmpty)
        #expect(SquabbleActivity.reminder(read, billTitle: "Pub").kind == .claimsNudged)
    }
}
