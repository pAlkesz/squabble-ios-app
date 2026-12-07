/// The creator removes someone through the `removeMember` Cloud Function, which checks they're
/// settled (docs/specs/groups.md, "Removing members"). Needs a connection.
nonisolated protocol MemberRemovalService: Sendable {
    func remove(_ uid: String, from groupID: String) async throws(MemberRemovalError)
}
