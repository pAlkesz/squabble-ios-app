import Foundation

/// Mapping from `users/{uid}/invitations/{groupID}`, kept free of Firebase types: the adapter
/// converts timestamps to `Date` first.
nonisolated extension SquabbleInvitation {
    init?(id: String, firestoreData data: [String: Any]) {
        guard let name = data["name"] as? String, let invitedBy = data["invitedBy"] as? String else { return nil }
        self.init(
            id: id,
            name: name,
            image: (data["image"] as? [String: Any]).flatMap(SquabbleImage.init(firestoreData:)) ?? .default(for: id),
            invitedBy: invitedBy,
            invitedByName: data["invitedByName"] as? String ?? "",
            invitedByAvatar: (data["invitedByAvatar"] as? [String: Any]).flatMap(Avatar.init(firestoreData:)),
            invitedAt: data["invitedAt"] as? Date,
            memberCount: (data["memberCount"] as? NSNumber)?.intValue
        )
    }
}

nonisolated extension InvitedPerson {
    init(id: String, firestoreData data: [String: Any]) {
        self.init(
            id: id,
            displayName: data["displayName"] as? String ?? "",
            handle: (data["handle"] as? String).flatMap { try? Handle(validating: $0) },
            avatar: (data["avatar"] as? [String: Any]).flatMap(Avatar.init(firestoreData:)) ?? .preset(.default(for: id)),
            invitedBy: data["invitedBy"] as? String,
            invitedAt: data["invitedAt"] as? Date
        )
    }
}
