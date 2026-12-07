/// Works out which of the user's groups hold an out-of-date copy of their profile. Each member
/// keeps their own entry current: the rules let a member edit only their own. (Payment details
/// are copied by the Cloud Functions, docs/specs/groups.md.)
nonisolated enum OwnEntrySync {
    struct Update: Equatable {
        let groupID: String
        let entry: GroupMember
    }

    static func updates(
        for groups: [SquabbleGroup],
        profile: UserProfile
    ) -> [Update] {
        groups.compactMap { group in
            // Archived squabbles are read-only for everyone.
            guard !group.isArchived,
                  group.memberIds.contains(profile.id),
                  let entry = group.members[profile.id],
                  !entry.matches(profile)
            else { return nil }
            var updated = entry
            updated.displayName = profile.displayName
            updated.handle = profile.handle
            updated.avatar = profile.avatar
            return Update(groupID: group.id, entry: updated)
        }
    }
}
