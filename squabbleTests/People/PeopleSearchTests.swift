import Foundation
import Testing
@testable import squabble

struct PeopleSearchTests {
    private static func person(_ id: String, _ name: String, handle: String) -> Person {
        Person(id: id, displayName: name, handle: try? Handle(validating: handle), avatar: .preset(.default(for: id)))
    }

    private let people = [
        person("b", "Béla Kovács", handle: "bela_k"),
        person("a", "Anna", handle: "annie"),
        person("c", "Cili", handle: "cili_99"),
    ]

    @Test func anEmptyQueryKeepsEveryoneInOrder() {
        #expect(PeopleSearch.filter(people, query: "  ").map(\.id) == ["b", "a", "c"])
    }

    @Test func namesMatchIgnoringCaseAndAccents() {
        #expect(PeopleSearch.filter(people, query: "BELA").map(\.id) == ["b"])
        #expect(PeopleSearch.filter(people, query: "kovacs").map(\.id) == ["b"])
    }

    @Test func handlesMatchWithOrWithoutTheAt() {
        #expect(PeopleSearch.filter(people, query: "@annie").map(\.id) == ["a"])
        #expect(PeopleSearch.filter(people, query: "_99").map(\.id) == ["c"])
    }

    @Test func aHandleNobodyOnTheListHasIsLookedUp() throws {
        #expect(PeopleSearch.handleToLookUp("@Zoli_1", in: people) == (try Handle(validating: "zoli_1")))
    }

    @Test func aHandleOnTheListIsNotLookedUp() {
        #expect(PeopleSearch.handleToLookUp("annie", in: people) == nil)
    }

    @Test func somethingThatIsntAHandleIsNotLookedUp() {
        #expect(PeopleSearch.handleToLookUp("Béla K", in: people) == nil)
        #expect(PeopleSearch.handleToLookUp("ab", in: people) == nil)
    }
}
