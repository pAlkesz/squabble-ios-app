import Foundation
import Testing
@testable import squabble

struct PersonStandingTests {
    private let rates = ExchangeRates(date: "2026-12-08", unitsPerEuro: ["HUF": 400])

    private func squabble(_ id: String, _ balances: [String: Int64], currency: String = "EUR", archived: Bool = false) -> SquabbleGroup {
        var group = SquabbleGroup(id: id, name: id, currencyCode: currency, createdBy: "me", memberIds: Array(balances.keys).sorted(), members: [:])
        group.balances = balances
        if archived { group.archivedAt = Date(timeIntervalSince1970: 0) }
        return group
    }

    private func standings(_ groups: [SquabbleGroup], rates: ExchangeRates? = nil) -> [String: PersonStanding] {
        PersonStanding.standings(groups: groups, uid: "me", homeCurrencyCode: "EUR", rates: rates)
    }

    @Test func followsTheSettleUpPlanNotWhoPaid() {
        // Anna owes 30, Bob 10; I'm owed 40. The plan has both pay me.
        let result = standings([squabble("a", ["me": 4000, "anna": -3000, "bob": -1000])])
        #expect(result["anna"]?.total.headline == Money(minorUnits: 3000, currencyCode: "EUR"))
        #expect(result["bob"]?.direction == .owesYou)
    }

    @Test func thePlanCanRouteMoneyPastTheUser() {
        // Anna owes 20 and Bob is owed 20: she pays him, and the user is square with both.
        let result = standings([squabble("a", ["me": 0, "anna": -2000, "bob": 2000])])
        #expect(result["anna"]?.direction == .square)
        #expect(result["bob"]?.direction == .square)
        #expect(result["anna"]?.shares.map(\.groupID) == ["a"])
    }

    @Test func addsUpAcrossSquabblesInTheHomeCurrency() {
        let result = standings([
            squabble("a", ["me": 1000, "anna": -1000]),
            squabble("b", ["me": -80, "anna": 80], currency: "HUF"),
        ], rates: rates)
        // +10.00 € − 80 Ft (0.20 €)
        #expect(result["anna"]?.total.headline == Money(minorUnits: 980, currencyCode: "EUR"))
        #expect(result["anna"]?.shares.count == 2)
    }

    @Test func archivedSquabblesDontCount() {
        let result = standings([squabble("a", ["me": 1000, "anna": -1000], archived: true)])
        #expect(result["anna"] == nil)
    }

    @Test func youOweShowsAsYouOwe() {
        let result = standings([squabble("a", ["me": -500, "anna": 500])])
        #expect(result["anna"]?.direction == .youOwe)
        #expect(result["anna"]?.total.magnitudeText == Money(minorUnits: 500, currencyCode: "EUR").formatted())
    }

    @Test func squabblesWithoutTheUserAreLeftOut() {
        let result = standings([squabble("a", ["anna": -500, "bob": 500])])
        #expect(result.isEmpty)
    }
}

struct PeopleListTests {
    private func person(_ id: String, sharedAt seconds: TimeInterval? = nil) -> Person {
        Person(
            id: id, displayName: id.capitalized, handle: try? Handle(validating: id), avatar: .preset(.default(for: id)),
            lastSharedAt: seconds.map { Date(timeIntervalSince1970: $0) }
        )
    }

    private func squabble(_ id: String, _ balances: [String: Int64], at seconds: TimeInterval = 0) -> SquabbleGroup {
        var group = SquabbleGroup(id: id, name: id, currencyCode: "EUR", createdBy: "me", memberIds: Array(balances.keys).sorted(), members: [:])
        group.balances = balances
        group.updatedAt = Date(timeIntervalSince1970: seconds)
        return group
    }

    private func list(_ people: [Person], _ groups: [SquabbleGroup], pinned: Set<String> = [], filter: BalanceFilter? = nil, query: String = "") -> PeopleList {
        PeopleList(people: people, groups: groups, uid: "me", pinnedIDs: pinned, filter: filter, query: query, homeCurrencyCode: "EUR", rates: nil)
    }

    @Test func latestSharedActivityComesFirstWhateverTheMoney() {
        let groups = [
            squabble("old", ["me": 900, "anna": -900], at: 100),
            squabble("new", ["me": 0, "bob": 0], at: 300),
        ]
        // Cili shares nothing open any more; she last shared one at 200.
        let result = list([person("anna"), person("bob"), person("cili", sharedAt: 200), person("me")], groups)
        #expect(result.others.map(\.id) == ["bob", "cili", "anna"])
        #expect(result.pinned.isEmpty)
        #expect(result.owedTotal.headline == Money(minorUnits: 900, currencyCode: "EUR"))
        #expect(result.owedCount == 1)
        #expect(result.owingCount == 0)
    }

    @Test func pinnedPeopleGoOnTop() {
        let groups = [squabble("a", ["me": 0, "anna": 0], at: 100), squabble("b", ["me": 0, "bob": 0], at: 200)]
        let result = list([person("anna"), person("bob")], groups, pinned: ["anna"])
        #expect(result.pinned.map(\.id) == ["anna"])
        #expect(result.others.map(\.id) == ["bob"])
    }

    @Test func aFilterIsOneListBiggestFirstAndGoesWithNobodyLeft() {
        let groups = [
            squabble("a", ["me": 100, "anna": -100], at: 400),
            squabble("b", ["me": 900, "bob": -900], at: 100),
            squabble("c", ["me": -50, "cili": 50], at: 300),
        ]
        let people = [person("anna"), person("bob"), person("cili")]
        let owed = list(people, groups, pinned: ["anna"], filter: .owedToYou)
        #expect(owed.pinned.isEmpty)
        #expect(owed.others.map(\.id) == ["bob", "anna"])
        #expect(list(people, groups, filter: .youOwe).others.map(\.id) == ["cili"])
        let settled = [squabble("a", ["me": 0, "anna": 0])]
        let none = list(people, settled, filter: .owedToYou)
        #expect(none.filter == nil)
        #expect(none.others.count == 3)
    }

    @Test func unsettledIsEveryoneOwingEitherWay() {
        let groups = [
            squabble("a", ["me": 100, "anna": -100], at: 400),
            squabble("b", ["me": 0, "bob": 0], at: 100),
            squabble("c", ["me": -50, "cili": 50], at: 300),
        ]
        let people = [person("anna"), person("bob"), person("cili")]
        let unsettled = list(people, groups, filter: .unsettled)
        #expect(unsettled.others.map(\.id) == ["anna", "cili"])
        #expect(unsettled.availableFilters == [.unsettled, .youOwe, .owedToYou])
        let owedOnly = list(people, [squabble("a", ["me": 100, "anna": -100])])
        #expect(owedOnly.availableFilters == [.unsettled, .owedToYou])
    }

    @Test func searchingIsOneListByRecency() {
        let groups = [squabble("a", ["me": 0, "anna": 0, "bela": 0], at: 100), squabble("b", ["me": 0, "bob": 0], at: 200)]
        let people = [person("anna"), Person(id: "bela", displayName: "Béla", handle: try? Handle(validating: "bela_x"), avatar: .preset(.default(for: "bela"))), person("bob")]
        let result = list(people, groups, pinned: ["anna"], query: "BEL")
        #expect(result.pinned.isEmpty)
        #expect(result.others.map(\.id) == ["bela"])
    }

    @Test func theSubtitleCountsOpenSharedSquabblesAndNamesTheLatest() {
        var archived = squabble("archived", ["me": 0, "anna": 0], at: 500)
        archived.archivedAt = Date(timeIntervalSince1970: 500)
        let groups = [squabble("Ski trip", ["me": 0, "anna": 0], at: 100), squabble("Pizza", ["me": 0, "anna": 0], at: 300), archived]
        let entry = list([person("anna")], groups).others.first
        #expect(entry?.sharedCount == 2)
        #expect(entry?.latestSquabble?.name == "Pizza")
        #expect(entry?.lastInteraction == Date(timeIntervalSince1970: 300))
    }
}

struct SquabbleSearchTests {
    @Test func matchesNamesIgnoringCaseAndAccents() {
        #expect(SquabbleSearch.matches("Kávéház", query: " kaveh "))
        #expect(SquabbleSearch.matches("Ski trip", query: ""))
        #expect(!SquabbleSearch.matches("Ski trip", query: "pizza"))
    }
}
