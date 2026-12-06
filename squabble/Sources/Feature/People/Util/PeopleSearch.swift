import Foundation

/// Filters the People list as the user types (docs/specs/people.md, "Behaviour in the app"):
/// by display name or handle, ignoring case and diacritics, so "bela" finds "Béla".
nonisolated enum PeopleSearch {
    static func filter(_ people: [Person], query: String) -> [Person] {
        let needle = folded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let bare = needle.hasPrefix("@") ? String(needle.dropFirst()) : needle
        guard !bare.isEmpty else { return people }
        return people.filter { person in
            folded(person.displayName).contains(bare) || (person.handle?.rawValue.contains(bare) ?? false)
        }
    }

    /// The handle to look up on the server: only when the query is a valid handle nobody on
    /// the list already has.
    static func handleToLookUp(_ query: String, in people: [Person]) -> Handle? {
        guard let handle = try? Handle(validating: query) else { return nil }
        return people.contains { $0.handle == handle } ? nil : handle
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
