import SwiftUI

/// Home's tile of invitations from people the user hasn't squabbled with
/// (docs/specs/groups.md, "Where invitations show"), laid out like the squabbles tile: the
/// newest three, and the title's chevron and "See all" pushing the full page, where several
/// can be answered at once. Each row opens the invitation, where it's answered. Only shown
/// while there are any.
struct SquabbleInvitationsTile: View {
    @Environment(GroupsStore.self) private var groups

    var body: some View {
        HomeTile(
            title: Text("Invitations", comment: "Home: title of the tile listing invitations to squabbles."),
            destination: .page(.invitations),
            hasMore: groups.invitations.count > Self.count
        ) {
            ForEach(groups.invitations.prefix(Self.count)) { invitation in
                NavigationLink(value: HomeRoute.invitation(id: invitation.id)) {
                    SquabbleInvitationRow(invitation: invitation, pictureSize: 48, showsOutline: false)
                }
                .buttonStyle(.plain)
                .transition(SquabbleRow.arrival)
            }
        }
        .animation(SquabbleRow.reorder, value: groups.invitations.prefix(Self.count).map(\.id))
    }

    private static let count = 3
}
