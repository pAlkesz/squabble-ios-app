/// Changing someone else's membership goes through Cloud Functions, which check who may
/// (docs/specs/groups.md, "Members page"): the creator removes a settled member
/// (`removeMember`), the inviter or the creator withdraws an open invitation
/// (`withdrawInvitation`). Both need a connection.
nonisolated protocol MembershipService: Sendable {
    func remove(_ uid: String, from groupID: String) async throws(MembershipError)
    func withdrawInvitation(of uid: String, to groupID: String) async throws(MembershipError)
}
