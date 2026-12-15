import Testing
@testable import squabble

@MainActor
struct ClaimerSummaryTests {
    private let people = (1...10).map { "p\($0)" }

    @Test func aFewAreNamed() {
        #expect(ClaimerSummary(owners: ["p1"], people: people) == .names(["p1"]))
        #expect(ClaimerSummary(owners: ["p1", "p4", "p9"], people: people) == .names(["p1", "p4", "p9"]))
    }

    @Test func manyAreTwoNamesAndACount() {
        let owners = Array(people.prefix(7))
        #expect(ClaimerSummary(owners: owners, people: people) == .namesAndOthers(["p1", "p2"], others: 5))
    }

    @Test func nearlyEveryoneNamesWhoIsMissing() {
        #expect(ClaimerSummary(owners: Array(people.dropLast()), people: people) == .everyoneBut(["p10"]))
        #expect(ClaimerSummary(owners: Array(people.dropFirst(2)), people: people) == .everyoneBut(["p1", "p2"]))
        #expect(ClaimerSummary(owners: ["p1", "p2", "p3"], people: ["p1", "p2", "p3", "p4"]) == .everyoneBut(["p4"]))
    }

    @Test func everyoneIsEveryone() {
        #expect(ClaimerSummary(owners: people, people: people) == .everyone)
        #expect(ClaimerSummary(owners: ["p1"], people: ["p1"]) == .names(["p1"]))
        #expect(ClaimerSummary(owners: ["p1", "p2"], people: ["p1", "p2", "p3"]) == .names(["p1", "p2"]))
    }
}
