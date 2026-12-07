import FactoryKit
import SwiftUI

/// The info page's Invite tile: the system share sheet with the invite link. Until the link
/// is known (never made, and offline) it opens the invite sheet instead, which can retry.
struct SquabbleInviteTile: View {
    let group: SquabbleGroup

    @Injected(\.inviteRepository) private var invites
    @State private var fetchedCode: String?
    @State private var isShowingSheet = false

    var body: some View {
        Group {
            if let url {
                ShareLink(
                    item: url,
                    subject: Text(verbatim: group.name),
                    message: Text("Join “\(group.name)” on Squabble. Bring your wallet.", comment: "Invite share sheet: the message that goes with the link; the squabble's name.")
                ) {
                    label
                }
            } else {
                Button {
                    isShowingSheet = true
                } label: {
                    label
                }
            }
        }
        .buttonStyle(.plain)
        .task(id: group.id) {
            guard group.inviteCode == nil, fetchedCode == nil else { return }
            fetchedCode = try? await invites.inviteCode(for: group.id)
        }
        .sheet(isPresented: $isShowingSheet) {
            SquabbleInviteSheet(groupID: group.id)
        }
    }

    /// The group's own copy first: it follows a reset, a fetched one doesn't.
    private var url: URL? {
        (group.inviteCode ?? fetchedCode).flatMap(InviteLink.url(code:))
    }

    private var label: some View {
        SquabbleInfoTileLabel(title: Text("Invite", comment: "Squabble info: tile that opens the share sheet with the invite link.")) {
            Image(systemName: "square.and.arrow.up")
        }
    }
}
