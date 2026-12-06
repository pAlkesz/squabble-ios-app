/// The signed-in user's invitations to squabbles. Accepting goes through
/// `InviteRepository.acceptInvitation`, which needs a connection; declining works offline.
nonisolated protocol InvitationRepository: Sendable {
    /// Newest first, from the cache first, then every change.
    func invitationChanges(for uid: String) -> AsyncThrowingStream<[SquabbleInvitation], Error>

    /// Deletes the invitation; `invitationGone` then tidies the squabble. Cache first.
    func decline(_ groupID: String, uid: String) throws
}
