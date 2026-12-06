import Foundation

/// Mapping from `users/{uid}/people/{id}`, kept free of Firebase types: the adapter converts
/// timestamps to `Date` first.
nonisolated extension Person {
    enum Field {
        static let displayName = "displayName"
        static let handle = "handle"
        static let avatar = "avatar"
        static let firstSharedAt = "firstSharedAt"
        static let lastSharedAt = "lastSharedAt"
    }

    /// Never fails: a copy the app can't fully read still names someone it knows.
    init(id: String, firestoreData data: [String: Any]) {
        self.init(
            id: id,
            displayName: data[Field.displayName] as? String ?? "",
            handle: (data[Field.handle] as? String).flatMap { try? Handle(validating: $0) },
            avatar: (data[Field.avatar] as? [String: Any]).flatMap(Avatar.init(firestoreData:)) ?? .preset(.default(for: id)),
            firstSharedAt: data[Field.firstSharedAt] as? Date,
            lastSharedAt: data[Field.lastSharedAt] as? Date
        )
    }
}
