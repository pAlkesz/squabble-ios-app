import Foundation
import Testing
@testable import squabble

struct BillItemSplitTests {
    private let group = SquabbleGroup(
        id: "g", name: "Flat", currencyCode: "EUR", createdBy: "anna",
        memberIds: ["anna", "bela", "cili"],
        members: Dictionary(uniqueKeysWithValues: ["anna", "bela", "cili"].map { ($0, GroupMember(profile: GroupTestData.profile($0))) })
    )

    private let receipt = ScannedReceipt(
        title: "Pub",
        total: Money(minorUnits: 4400, currencyCode: "EUR"),
        items: [
            BillItem(id: "pizza", name: "Pizza", amountMinor: 3000, sharedBy: []),
            BillItem(id: "beer", name: "BIRRA", amountMinor: 1000, sharedBy: [], translations: ["en": "Beer", "hu": "Sör"], language: "it", category: .alcohol),
        ]
    )

    private func scannedDraft() -> BillDraft {
        var draft = BillDraft(newBillIn: group, by: "anna", id: "bill")
        draft.apply(receipt)
        return draft
    }

    @Test func aScanFillsTheFormAndOpensOnItems() {
        let draft = scannedDraft()
        #expect(draft.total == Money(minorUnits: 4400, currencyCode: "EUR"))
        #expect(draft.validTitle == "Pub")
        #expect(draft.mode == .items)
        #expect(draft.modes.contains(.items))
        #expect(draft.problem == .unclaimedItems(2))
        #expect(!BillDraft(newBillIn: group, by: "anna").modes.contains(.items))
    }

    @Test func theTipFollowsWhatEachPersonHad() throws {
        var draft = scannedDraft()
        draft.toggle("anna", onItem: "pizza")
        draft.toggle("bela", onItem: "beer")
        let bill = try #require(draft.makeBill(by: "anna"))
        #expect(bill.split == .byItem)
        #expect(bill.shares == ["anna": 3300, "bela": 1100])
        #expect(bill.items.count == 2)
        #expect(bill.shares.values.reduce(0, +) == bill.totalMinor)
    }

    @Test func everyoneGoesOnAnItemAndOffAgain() {
        var draft = scannedDraft()
        let people = ["anna", "bela", "cili"]
        draft.toggle("bela", onItem: "pizza")
        draft.toggleEveryone(people, onItem: "pizza")
        #expect(draft.items.first { $0.id == "pizza" }?.sharedBy == Set(people))
        draft.toggleEveryone(people, onItem: "pizza")
        #expect(draft.items.first { $0.id == "pizza" }?.sharedBy.isEmpty == true)
        #expect(draft.items.first { $0.id == "beer" }?.sharedBy.isEmpty == true)
    }

    @Test func anEditOpensOnItemsAgain() throws {
        var draft = scannedDraft()
        draft.toggle("anna", onItem: "pizza")
        draft.toggle("cili", onItem: "pizza")
        draft.toggle("bela", onItem: "beer")
        let bill = try #require(draft.makeBill(by: "anna"))
        let edit = BillDraft(editing: bill, in: group)
        #expect(edit.mode == .items)
        #expect(edit.shares == bill.shares)
    }

    @Test func anotherTabDropsTheItemsFromTheBill() throws {
        var draft = scannedDraft()
        draft.setMode(.amount)
        let bill = try #require(draft.makeBill(by: "anna"))
        #expect(bill.items.isEmpty)
        #expect(bill.split == .equally)
    }

    @Test func itemsSurviveTheTripToFirestore() throws {
        var draft = scannedDraft()
        draft.toggle("anna", onItem: "pizza")
        draft.toggle("bela", onItem: "beer")
        let bill = try #require(draft.makeBill(by: "anna"))
        var data = bill.firestoreData
        data[Bill.Field.createdBy] = "anna"
        let read = try #require(Bill(id: bill.id, firestoreData: data))
        #expect(read.items == bill.items)
        #expect(read.items.last?.name(in: "hu", translated: true) == "Sör")
        #expect(read.split == .byItem)
    }
}
