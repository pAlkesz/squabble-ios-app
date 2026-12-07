nonisolated protocol GroupRepository: Sendable {
    /// The groups `uid` is a current member of, from the cache first, then every change.
    func groupChanges(for uid: String) -> AsyncThrowingStream<[SquabbleGroup], Error>
    /// One squabble the user is only invited to, which the members query leaves out. `nil`
    /// once the server says it isn't there; the cache alone never says so.
    func groupChanges(id: String) -> AsyncThrowingStream<SquabbleGroup?, Error>

    /// Lands in the local cache straight away and syncs when it can, so creating a squabble
    /// works offline. Only throws if the write can't be made at all.
    func createGroup(_ group: SquabbleGroup) throws

    /// Rewrites the signed-in member's own copy of their profile and payment details,
    /// keeping when they joined. Same cache-first behaviour as `createGroup`.
    func updateOwnEntry(_ member: GroupMember, in groupID: String) throws

    /// Any member, cache first. Doesn't bump `updatedAt`, so a rename doesn't reshuffle the lists.
    func updateDetails(name: String, image: SquabbleImage, in groupID: String) throws

    /// Takes `uid` out of `memberIds`, keeping their entry with when they left, and hands the
    /// creator's role to `successor` when they held it. Cache first.
    func leave(_ groupID: String, uid: String, successor: String?) throws

    /// Creator only. Archiving makes the squabble read-only for everyone.
    func setArchived(_ isArchived: Bool, groupID: String) throws

    /// Creator only, or the last member leaving. `deleteGroupData` deletes what's under it.
    func delete(_ groupID: String) throws

    /// Files the squabble's name and picture with the reason, for the developer to look at.
    func report(_ group: SquabbleGroup, _ report: ChatReport, by uid: String) throws
}
