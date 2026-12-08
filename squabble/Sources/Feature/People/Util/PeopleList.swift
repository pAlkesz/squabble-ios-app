import Foundation

/// What the People tab lists (docs/specs/people.md, "The People screen"): the people the user
/// pinned, then everyone else, each by when the two last had something going on in a squabble
/// they share, like a conversation list. Filtered to who owes the user (or whom the user owes),
/// it's one list, biggest amount first; searching, one list by recency. The strip's totals are
/// everyone's, whatever is filtered.
nonisolated struct PeopleList: Equatable, Sendable {
    enum Filter: Equatable, Sendable {
        case owesYou
        case youOwe
    }

    struct Entry: Identifiable, Equatable, Sendable {
        let person: Person
        /// Nil when they share no open squabble any more.
        let standing: PersonStanding?
        /// How many open squabbles the two share, and the name of the one with the latest activity.
        let sharedCount: Int
        let latestSquabbleName: String?
        /// The latest activity in a squabble they share, or when they last shared one.
        let lastInteraction: Date?

        var id: String { person.id }

        var direction: PersonStanding.Direction {
            standing?.direction ?? .square
        }
    }

    let pinned: [Entry]
    let others: [Entry]
    let owedTotal: HomeTotal
    let owingTotal: HomeTotal
    let owedCount: Int
    let owingCount: Int
    /// The filter in force: none when nobody is on that side any more.
    let filter: Filter?

    var isEmpty: Bool { pinned.isEmpty && others.isEmpty }

    init(
        people: [Person],
        groups: [SquabbleGroup],
        uid: String,
        pinnedIDs: Set<String> = [],
        filter: Filter? = nil,
        query: String = "",
        homeCurrencyCode: String,
        rates: ExchangeRates?
    ) {
        let standings = PersonStanding.standings(groups: groups, uid: uid, homeCurrencyCode: homeCurrencyCode, rates: rates)
        let open = GroupsStore.sorted(groups.filter { !$0.isArchived && $0.isMember(uid) })
        let entries = people.filter { $0.id != uid }.map { person in
            let shared = open.filter { $0.memberIds.contains(person.id) }
            // A squabble with no timestamp yet was only just created.
            let latest = shared.first.map { $0.updatedAt ?? .now }
            return Entry(
                person: person,
                standing: standings[person.id],
                sharedCount: shared.count,
                latestSquabbleName: shared.first?.name,
                lastInteraction: [latest, person.lastSharedAt].compactMap(\.self).max()
            )
        }
        let owed = entries.filter { $0.direction == .owesYou }
        let owing = entries.filter { $0.direction == .youOwe }
        owedTotal = Self.total(of: owed, homeCurrencyCode: homeCurrencyCode, rates: rates)
        owingTotal = Self.total(of: owing, homeCurrencyCode: homeCurrencyCode, rates: rates)
        owedCount = owed.count
        owingCount = owing.count

        let filter: Filter? = switch filter {
        case .owesYou where !owed.isEmpty: .owesYou
        case .youOwe where !owing.isEmpty: .youOwe
        default: nil
        }
        self.filter = filter
        let matches = Set(PeopleSearch.filter(entries.map(\.person), query: query).map(\.id))
        let found = entries.filter { matches.contains($0.id) }
        if let filter {
            pinned = []
            others = found
                .filter { $0.direction == (filter == .owesYou ? .owesYou : .youOwe) }
                .sorted(by: Self.largestFirst)
        } else if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pinned = []
            others = found.sorted(by: Self.mostRecentFirst)
        } else {
            pinned = found.filter { pinnedIDs.contains($0.id) }.sorted(by: Self.mostRecentFirst)
            others = found.filter { !pinnedIDs.contains($0.id) }.sorted(by: Self.mostRecentFirst)
        }
    }

    private static func mostRecentFirst(_ lhs: Entry, _ rhs: Entry) -> Bool {
        let left = lhs.lastInteraction ?? .distantPast
        let right = rhs.lastInteraction ?? .distantPast
        return left != right ? left > right : byName(lhs, rhs)
    }

    private static func largestFirst(_ lhs: Entry, _ rhs: Entry) -> Bool {
        let left = abs(lhs.standing?.total.headline.amount ?? 0)
        let right = abs(rhs.standing?.total.headline.amount ?? 0)
        return left != right ? left > right : byName(lhs, rhs)
    }

    private static func byName(_ lhs: Entry, _ rhs: Entry) -> Bool {
        lhs.person.displayName.localizedStandardCompare(rhs.person.displayName) == .orderedAscending
    }

    private static func total(of entries: [Entry], homeCurrencyCode: String, rates: ExchangeRates?) -> HomeTotal {
        HomeTotal(
            amounts: entries.flatMap { $0.standing?.shares.map(\.amount) ?? [] },
            homeCurrencyCode: homeCurrencyCode,
            rates: rates
        )
    }
}
