import SwiftUI

/// Home's tile of invitations from people the user hasn't squabbled with
/// (docs/specs/groups.md, "Where invitations show"). Each row opens the invitation page, where
/// it's answered. Only shown while there are any.
struct SquabbleInvitationsTile: View {
    @Environment(GroupsStore.self) private var groups

    var body: some View {
        HomeTile(title: Text("Invitations", comment: "Home: title of the tile listing invitations to squabbles.")) {
            ForEach(groups.invitations) { invitation in
                NavigationLink(value: HomeRoute.invitation(id: invitation.id)) {
                    SquabbleInvitationRow(invitation: invitation, pictureSize: 48, showsOutline: false)
                }
                .buttonStyle(.plain)
                .transition(SquabbleRow.arrival)
            }
        }
        .animation(SquabbleRow.reorder, value: groups.invitations.map(\.id))
    }
}
