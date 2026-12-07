import SwiftUI

/// The archived squabbles, most recently active first, pushed from the account page: out of
/// the way of the ones still going, but their balances still count on home. Each opens its
/// squabble, read-only, where the creator can reopen or delete it.
struct ArchivedSquabblesView: View {
    @Environment(GroupsStore.self) private var groups

    var body: some View {
        // Filling the page either way, as on the invitations page: a scroll view around the
        // placeholder would size it to its content, not the screen.
        ZStack {
            if groups.archivedGroups.isEmpty {
                empty
                    .transition(.opacity)
            } else {
                ScrollView {
                    SquabbleListCard(groups: groups.archivedGroups)
                        .animation(SquabbleRow.reorder, value: groups.archivedGroups.map(\.id))
                        .padding(16)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                }
                // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
                .scrollEdgeEffectStyle(.soft, for: .top)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.snappy, value: groups.archivedGroups.isEmpty)
        .navigationTitle(Text("Archived squabbles", comment: "Archived squabbles page: navigation title; also its row on the account page."))
        .navigationBarTitleDisplayMode(.inline)
        .foregroundStyle(.white)
    }

    /// Reached when the last one is reopened while this page is up.
    private var empty: some View {
        SquabblePlaceholder(
            systemImage: "archivebox",
            title: Text("Nothing archived", comment: "Archived squabbles page: title when there are none."),
            message: Text("Every squabble's still very much going.", comment: "Archived squabbles page: under the title when there are none.")
        )
    }
}
