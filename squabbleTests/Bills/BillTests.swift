import Foundation
import Testing
@testable import squabble

struct BillTests {
    private let group = SquabbleGroup(
        id: "g", name: "Flat", currencyCode: "EUR", createdBy: "anna",
        memberIds: ["anna", "bela", "cili"],
        members: Dictionary(uniqueKeysWithValues: ["anna", "bela", "cili"].map { ($0, GroupMember(profile: GroupTestData.profile($0))) })
    )

    private func draft(_ amount: String, title: String = "Dinner", id: String = "bill") -> BillDraft {
        var draft = BillDraft(newBillIn: group, by: "anna", id: id)
        amount.forEach { draft.pressAmount(Self.key($0)) }
        draft.setTitle(title)
        return draft
    }

    private static func key(_ character: Character) -> AmountExpression.Key {
        if let digit = character.wholeNumberValue { return .digit(digit) }
        if character == "." { return .separator }
        if character == "=" { return .equals }
        return .operation(AmountExpression.Operator(rawValue: character) ?? .plus)
    }

    private func type(_ text: String, for uid: String, in draft: inout BillDraft) {
        text.forEach { draft.press(Self.key($0), for: uid) }
    }

    @Test func aNewBillIsSplitEquallyAndPaidByWhoeverAddsIt() throws {
        let bill = try #require(draft("84").makeBill(by: "anna"))
        #expect(bill.totalMinor == 8400)
        #expect(bill.shares == ["anna": 2800, "bela": 2800, "cili": 2800])
        #expect(bill.effect(on: "anna").minorUnits == 5600)
        #expect(bill.effect(on: "bela").minorUnits == -2800)
        #expect(["anna", "bela", "cili"].map { bill.effect(on: $0).minorUnits }.reduce(0, +) == 0)
    }

    @Test func nothingToSaveWithoutAnAmountATitleOrPeople() {
        #expect(!draft("").canSave)
        #expect(!draft("0").canSave)
        #expect(!draft("10", title: "  ").canSave)
        #expect(!draft("9999999999×99999").canSave)
        var nobody = draft("10")
        nobody.candidates.forEach { nobody.toggle($0) }
        #expect(!nobody.canSave)
    }

    @Test func leavingSomeoneOut() throws {
        var draft = draft("10")
        draft.toggle("cili")
        #expect(draft.shares == ["anna": 500, "bela": 500])
        #expect(!draft.includesEveryone)
    }

    @Test func aTypedAmountLeavesTheRestToTheOthers() throws {
        var draft = draft("10")
        type("4", for: "anna", in: &draft)
        #expect(draft.shares == ["anna": 400, "bela": 300, "cili": 300])
        #expect(draft.makeBill(by: "anna")?.split == .exactly)
        type("5", for: "bela", in: &draft)
        type("2", for: "cili", in: &draft)
        #expect(draft.problem == .amountsOff(Money(minorUnits: -100, currencyCode: "EUR")))
        #expect(!draft.canSave)
        draft.reset()
        #expect(draft.makeBill(by: "anna")?.split == .equally)
        #expect(!draft.isCustomized)
    }

    @Test func percentagesShareTheRestAndMustMakeAHundred() throws {
        var draft = draft("10")
        draft.setMode(.percent)
        #expect(draft.percents?.values.reduce(0, +) == BillDraft.whole)
        type("50", for: "anna", in: &draft)
        #expect(draft.percents == ["anna": 5000, "bela": 2500, "cili": 2500])
        let bill = try #require(draft.makeBill(by: "anna"))
        #expect(bill.split == .percent)
        #expect(bill.weights == ["anna": 5000, "bela": 2500, "cili": 2500])
        #expect(bill.shares == ["anna": 500, "bela": 250, "cili": 250])
        type("60", for: "bela", in: &draft)
        type("10", for: "cili", in: &draft)
        #expect(draft.problem == .percentOff(-2000))
        let edit = BillDraft(editing: bill, in: group)
        #expect(edit.mode == .percent)
        #expect(edit.makeBill(by: "anna")?.shares == bill.shares)
    }

    @Test func sharesSplitInProportion() throws {
        var draft = draft("9")
        draft.setMode(.shares)
        type("2", for: "anna", in: &draft)
        let bill = try #require(draft.makeBill(by: "anna"))
        #expect(bill.shares == ["anna": 450, "bela": 225, "cili": 225])
        #expect(bill.weights == ["anna": 2, "bela": 1, "cili": 1])
        draft.press(.delete, for: "anna")
        ["anna", "bela", "cili"].forEach { type("0", for: $0, in: &draft) }
        #expect(draft.problem == .noShares)
    }

    @Test func changingCurrencyKeepsTheAmountAtItsPrecision() {
        var draft = draft("12.5")
        draft.setCurrency("HUF")
        #expect(draft.total == Money(minorUnits: 13, currencyCode: "HUF"))
        #expect(draft.makeBill(by: "anna")?.currencyCode == "HUF")
    }

    @Test func editingKeepsWhoAddedItAndComesBackTheSame() throws {
        var original = try #require(draft("10").makeBill(by: "bela"))
        original.createdAt = Date(timeIntervalSince1970: 5)
        let edit = BillDraft(editing: original, in: group)
        let saved = try #require(edit.makeBill(by: "anna"))
        #expect(saved.createdBy == "bela")
        #expect(saved.updatedBy == "anna")
        #expect(saved.shares == original.shares)
        #expect(saved.totalMinor == original.totalMinor)
    }

    @Test func editingKeepsPeopleWhoHaveLeft() throws {
        let original = try #require(draft("9").makeBill(by: "anna"))
        var smaller = group
        smaller.memberIds = ["anna", "bela"]
        let edit = BillDraft(editing: original, in: smaller)
        #expect(edit.candidates == ["anna", "bela", "cili"])
        #expect(edit.makeBill(by: "anna")?.shares == original.shares)
        #expect(BillDraft(newBillIn: smaller, by: "anna").candidates == ["anna", "bela"])
    }

    @Test func leftoversMoveAroundButNotBetweenPhones() throws {
        let luckless = Set((0..<40).compactMap { index in
            draft("10", id: "bill\(index)").shares?.first { $0.value == 334 }?.key
        })
        #expect(luckless == ["anna", "bela", "cili"])
        #expect(BillSplit.rotated(["cili", "anna", "bela"], by: "x") == BillSplit.rotated(["anna", "bela", "cili"], by: "x"))
    }

    @Test func roundTripsThroughFirestore() throws {
        let bill = try #require(draft("10").makeBill(by: "anna"))
        let read = try #require(Bill(id: "bill", firestoreData: bill.firestoreData))
        #expect(read == bill)
        #expect(Bill(id: "bill", firestoreData: ["title": "x"]) == nil)
    }

    @Test func sides() throws {
        let bill = try #require(draft("9").makeBill(by: "anna"))
        let euros = { Money(minorUnits: $0, currencyCode: "EUR") }
        #expect(BillSide(bill: bill, uid: "anna") == .owedToYou(euros(600)))
        #expect(BillSide(bill: bill, uid: "bela") == .youOwe(to: "anna", euros(300)))
        #expect(BillSide(bill: bill, uid: "dora") == .notInvolved(euros(900)))
    }
}

struct AmountExpressionTests {
    private func typed(_ keys: [AmountExpression.Key], digits: Int = 2) -> AmountExpression {
        var expression = AmountExpression(fractionDigits: digits)
        keys.forEach { expression.press($0) }
        return expression
    }

    @Test func worksOutSums() {
        #expect(typed([.digit(1), .digit(2), .operation(.times), .digit(4), .digit(4)]).value == 528)
        #expect(typed([.digit(1), .digit(2), .operation(.plus)]).value == 12)
    }

    @Test func aFinishedSumGivesWayToItsResult() {
        let chained = typed([.digit(1), .digit(2), .operation(.plus), .digit(2), .operation(.plus)])
        #expect(chained.display(locale: Locale(identifier: "en_US")) == "14+")
        #expect(!chained.isCompleteSum)
        let then = typed([.digit(2), .operation(.plus), .digit(3), .operation(.times), .digit(4)])
        #expect(then.display(locale: Locale(identifier: "en_US")) == "5×4")
        #expect(then.isCompleteSum)
        #expect(then.value == 20)
        let stuck = typed([.digit(1), .operation(.dividedBy), .digit(0), .operation(.plus)])
        #expect(stuck.display(locale: Locale(identifier: "en_US")) == "1÷0")
    }

    @Test func roundsOnceAtTheEnd() {
        let third = typed([.digit(1), .digit(0), .operation(.dividedBy), .digit(3)])
        #expect(third.value == Decimal(string: "3.33"))
        #expect(typed([.digit(1), .digit(0), .operation(.dividedBy), .digit(3)], digits: 0).value == 3)
    }

    @Test func refusesWhatCantBeWorkedOut() {
        #expect(typed([.digit(1), .operation(.dividedBy), .digit(0)]).value == nil)
        #expect(typed([.digit(1), .operation(.minus), .digit(2)]).value == nil)
        #expect(typed([]).value == nil)
    }

    @Test func keepsToTheFieldsDecimals() {
        let euros = typed([.digit(1), .separator, .digit(2), .digit(3), .digit(4)])
        #expect(euros.display(locale: Locale(identifier: "en_US")) == "1.23")
        let forints = typed([.digit(1), .separator, .digit(2)], digits: 0)
        #expect(forints.value == 12)
    }

    @Test func equalsLeavesTheResultAndOperatorsReplaceEachOther() {
        var expression = typed([.digit(6), .operation(.plus), .operation(.times), .digit(7)])
        #expect(expression.value == 42)
        expression.press(.equals)
        #expect(!expression.hasOperator)
        #expect(expression.value == 42)
        expression.press(.delete)
        #expect(expression.value == 4)
    }

    @Test func aLeadingZeroIsReplaced() {
        #expect(typed([.digit(0), .digit(7)]).display(locale: Locale(identifier: "en_US")) == "7")
        #expect(typed([.separator, .digit(5)]).display(locale: Locale(identifier: "en_US")) == "0.5")
    }
}

struct CalendarDayTests {
    @Test func roundTrips() throws {
        let day = try #require(CalendarDay(rawValue: "2026-03-29"))
        #expect(day.rawValue == "2026-03-29")
        #expect(CalendarDay(day.date()) == day)
        #expect(CalendarDay(rawValue: "2026-3-29") == nil)
        #expect(CalendarDay(rawValue: "2026-13-01") == nil)
    }

    @Test func storedDaysAreGregorianWhateverThePhoneUses() throws {
        let buddhist = Calendar(identifier: .buddhist)
        let day = try #require(CalendarDay(rawValue: "2026-11-25"))
        #expect(CalendarDay(day.date(calendar: buddhist), calendar: buddhist) == day)
    }
}

struct ChatEntryTests {
    private func message(_ seconds: Double) -> ChatMessage {
        ChatMessage(id: "m\(Int(seconds))", authorID: "pal", createdAt: Date(timeIntervalSince1970: seconds), text: "x")
    }

    private func bill(_ seconds: Double) -> Bill {
        Bill(
            id: "b\(Int(seconds))", title: "x", date: CalendarDay(.now), currencyCode: "EUR", totalMinor: 1, paidBy: "pal",
            split: .equally, shares: ["pal": 1], createdBy: "pal", createdAt: Date(timeIntervalSince1970: seconds), updatedBy: "pal"
        )
    }

    @Test func mergesByTime() {
        var messages = PagedFeed<ChatMessage>(), bills = PagedFeed<Bill>()
        messages.show(latest: FeedPage(items: [message(1), message(3)], isFull: false, isFromCache: false))
        bills.show(latest: FeedPage(items: [bill(2), bill(4)], isFull: false, isFromCache: false))
        #expect(ChatEntry.merged(messages, bills).map(\.id) == ["m1", "b2", "m3", "b4"])
    }

    @Test func billsWaitForTheMessagesAroundThem() {
        var messages = PagedFeed<ChatMessage>(), bills = PagedFeed<Bill>()
        messages.show(latest: FeedPage(items: [message(10), message(11)], isFull: true, isFromCache: false))
        bills.show(latest: FeedPage(items: [bill(2), bill(12)], isFull: false, isFromCache: false))
        #expect(ChatEntry.merged(messages, bills).map(\.id) == ["m10", "m11", "b12"])
        messages.add(older: FeedPage(items: [message(1)], isFull: false, isFromCache: false), before: message(10))
        #expect(ChatEntry.merged(messages, bills).map(\.id) == ["m1", "b2", "m10", "m11", "b12"])
    }
}
