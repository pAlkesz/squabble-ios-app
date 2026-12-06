import Foundation

/// Invites go through Cloud Functions (`createInvite`, `resetInvite`, `previewInvite`,
/// `joinGroup`, `addMember`, `acceptInvitation`): a non-member can't read or write the
/// squabble, the code is minted on the server, and nobody can write someone else's entry.
/// All of them need a connection.
protocol InviteRepository: Sendable {
    /// The squabble's code, created the first time a member asks.
    func inviteCode(for groupID: String) async throws(InviteError) -> String
    /// Creator only: kills the current link and returns the new code.
    func resetInvite(for groupID: String) async throws(InviteError) -> String
    func preview(code: String) async throws(InviteError) -> InvitePreview
    /// Returns the squabble's id. Joining a squabble you're already in is fine.
    func join(code: String) async throws(InviteError) -> String
    /// Straight in if they're on the caller's People list, else an invitation. Adding a member
    /// or inviting again is fine.
    func addMember(_ uid: String, to groupID: String) async throws(InviteError) -> AddMemberResult
    /// Joins the squabble the user was invited to; `.gone` if it no longer exists.
    func acceptInvitation(to groupID: String) async throws(InviteError)
}
