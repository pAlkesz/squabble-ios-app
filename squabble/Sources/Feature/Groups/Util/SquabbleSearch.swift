import Foundation

/// Filters the squabbles list as the user types (docs/specs/groups.md, "The full list"): by
/// name, ignoring case and diacritics, so "kavehaz" finds "Kávéház". An empty query keeps all.
nonisolated enum SquabbleSearch {
    static func matches(_ name: String, query: String) -> Bool {
        let needle = folded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return needle.isEmpty || folded(name).contains(needle)
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
