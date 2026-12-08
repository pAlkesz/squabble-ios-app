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

struct PeopleSectionsTests {
    private func person(_ id: String) -> Person {
        Person(id: id, displayName: id.capitalized, handle: try? Handle(validating: id), avatar: .preset(.default(for: id)))
    }

    @Test func sortsByMoneyThenKeepsTheSquareInListOrder() {
        var group = SquabbleGroup(id: "g", name: "g", currencyCode: "EUR", createdBy: "me", memberIds: ["me", "anna", "bob", "cili", "dani", "emma"], members: [:])
        group.balances = ["me": 300, "anna": -100, "bob": -400, "cili": 200, "dani": 0, "emma": 0]
        let standings = PersonStanding.standings(groups: [group], uid: "me", homeCurrencyCode: "EUR", rates: nil)
        let sections = PeopleSections(
            people: ["emma", "dani", "cili", "bob", "anna", "zoe"].map(person),
            standings: standings,
            homeCurrencyCode: "EUR",
            rates: nil
        )
        // The plan: Bob pays me 300 and Cili 100, Anna pays Cili 100. So Anna, who owes too,
        // is square with me.
        #expect(sections.owesYou.map(\.id) == ["bob"])
        #expect(sections.youOwe.isEmpty)
        #expect(sections.square.map(\.id) == ["emma", "dani", "cili", "anna", "zoe"])
        #expect(sections.owedTotal.headline == Money(minorUnits: 300, currencyCode: "EUR"))
    }

    @Test func biggestAmountsComeFirstEitherWay() {
        func squabble(_ id: String, _ balances: [String: Int64]) -> SquabbleGroup {
            var group = SquabbleGroup(id: id, name: id, currencyCode: "EUR", createdBy: "me", memberIds: Array(balances.keys), members: [:])
            group.balances = balances
            return group
        }
        let groups = [
            squabble("a", ["me": 100, "anna": -100]),
            squabble("b", ["me": 900, "bob": -900]),
            squabble("c", ["me": -50, "cili": 50]),
            squabble("d", ["me": -700, "dani": 700]),
        ]
        let sections = PeopleSections(
            people: ["anna", "bob", "cili", "dani"].map(person),
            standings: PersonStanding.standings(groups: groups, uid: "me", homeCurrencyCode: "EUR", rates: nil),
            homeCurrencyCode: "EUR",
            rates: nil
        )
        #expect(sections.owesYou.map(\.id) == ["bob", "anna"])
        #expect(sections.youOwe.map(\.id) == ["dani", "cili"])
        #expect(sections.owingTotal.headline == Money(minorUnits: -750, currencyCode: "EUR"))
    }
}
