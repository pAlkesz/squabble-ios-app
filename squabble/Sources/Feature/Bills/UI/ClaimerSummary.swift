import Foundation

/// Who had an item, short enough for one line however big the squabble: everyone, everyone
/// but a couple, up to three names, or two names and how many others.
enum ClaimerSummary: Equatable {
    case everyone
    case everyoneBut([String])
    case names([String])
    case namesAndOthers([String], others: Int)

    /// `owners` and `people` in the order they're shown, `owners` a subset of `people`.
    init(owners: [String], people: [String]) {
        let missing = people.filter { !owners.contains($0) }
        if missing.isEmpty, people.count > 1 {
            self = .everyone
        } else if owners.count >= 3, missing.count <= 2 {
            self = .everyoneBut(missing)
        } else if owners.count <= 3 {
            self = .names(owners)
        } else {
            self = .namesAndOthers(Array(owners.prefix(2)), others: owners.count - 2)
        }
    }

    func text(in group: SquabbleGroup, me: String) -> String {
        switch self {
        case .everyone:
            return String(localized: "Everyone", comment: "Bill split, items: an item everyone had.")
        case .everyoneBut(let missing):
            let names = missing.map { BillText.nameInPhrase(of: $0, in: group, me: me) }.formatted(.list(type: .and))
            return String(localized: "Everyone but \(names)", comment: "Bill split, items: an item all but one or two people had; their names.")
        case .names(let owners):
            return owners.map { BillText.name(of: $0, in: group, me: me) }.formatted(.list(type: .and))
        case .namesAndOthers(let first, let others):
            let a = BillText.name(of: first[0], in: group, me: me)
            let b = BillText.name(of: first[1], in: group, me: me)
            return String(localized: "\(a), \(b) and \(others) others", comment: "Bill split, items: who had an item, when it's many people; two names, then how many more (always 2 or more).")
        }
    }
}
