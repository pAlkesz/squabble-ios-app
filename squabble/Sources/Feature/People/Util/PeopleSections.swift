import Foundation

/// The People screen's three sections (docs/specs/people.md, "The People screen"): who owes the
/// user, biggest first; whom the user owes, biggest first; then everyone square, most recently
/// shared first. Each money section comes with its total in the home currency.
nonisolated struct PeopleSections: Equatable, Sendable {
    struct Entry: Identifiable, Equatable, Sendable {
        let person: Person
        /// Nil when they share no open squabble any more.
        let standing: PersonStanding?

        var id: String { person.id }
    }

    let owesYou: [Entry]
    let youOwe: [Entry]
    let square: [Entry]
    let owedTotal: HomeTotal
    let owingTotal: HomeTotal

    /// `people` most recently shared first, as the People list keeps them.
    init(people: [Person], standings: [String: PersonStanding], homeCurrencyCode: String, rates: ExchangeRates?) {
        let entries = people.map { Entry(person: $0, standing: standings[$0.id]) }
        let largestFirst: (Entry, Entry) -> Bool = { lhs, rhs in
            let left = abs(lhs.standing?.total.headline.amount ?? 0)
            let right = abs(rhs.standing?.total.headline.amount ?? 0)
            return left != right ? left > right : lhs.person.displayName.localizedStandardCompare(rhs.person.displayName) == .orderedAscending
        }
        owesYou = entries.filter { $0.standing?.direction == .owesYou }.sorted(by: largestFirst)
        youOwe = entries.filter { $0.standing?.direction == .youOwe }.sorted(by: largestFirst)
        square = entries.filter { ($0.standing?.direction ?? .square) == .square }
        owedTotal = Self.total(of: owesYou, homeCurrencyCode: homeCurrencyCode, rates: rates)
        owingTotal = Self.total(of: youOwe, homeCurrencyCode: homeCurrencyCode, rates: rates)
    }

    private static func total(of entries: [Entry], homeCurrencyCode: String, rates: ExchangeRates?) -> HomeTotal {
        HomeTotal(
            amounts: entries.flatMap { $0.standing?.shares.map(\.amount) ?? [] },
            homeCurrencyCode: homeCurrencyCode,
            rates: rates
        )
    }
}
