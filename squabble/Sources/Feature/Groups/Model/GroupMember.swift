import Foundation

/// A member's entry in a squabble: a copy of their public profile. Their payment details are
/// kept apart (`GroupPaymentRepository`), since people with an open invitation read the group.
/// Former and deleted members keep their entry, so old bills still show who was involved.
nonisolated struct GroupMember: Identifiable, Equatable, Sendable {
    let id: String
    var displayName: String
    var handle: Handle?
    var avatar: Avatar
    /// `nil` until the server has stamped it.
    var joinedAt: Date?
    var leftAt: Date?
    /// The account is gone; everything personal has been stripped.
    var isDeleted = false

    init(
        id: String,
        displayName: String,
        handle: Handle?,
        avatar: Avatar,
        joinedAt: Date? = nil,
        leftAt: Date? = nil,
        isDeleted: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.handle = handle
        self.avatar = avatar
        self.joinedAt = joinedAt
        self.leftAt = leftAt
        self.isDeleted = isDeleted
    }

    init(profile: UserProfile) {
        self.init(id: profile.id, displayName: profile.displayName, handle: profile.handle, avatar: profile.avatar)
    }

    /// Whether this entry already shows what the member's own profile says.
    func matches(_ profile: UserProfile) -> Bool {
        displayName == profile.displayName && handle == profile.handle && avatar == profile.avatar
    }
}
