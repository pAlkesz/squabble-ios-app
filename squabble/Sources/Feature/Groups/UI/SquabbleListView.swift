import SwiftUI

/// Every squabble the user is in, most recently active first, laid out like Revolut's
/// conversation list: cards of big pictures with the date on the right; pinned ones in their own
/// card at the top, archived ones last. Pushed from home's tile. Long-pressing an open one
/// pins or unpins it.
/// Its `+` presents the create sheet from this page rather than from home: presented from home,
/// the zoom out of a pushed page's toolbar button only sometimes happened.
struct SquabbleListView: View {
    let currencyCode: String
    let onCreated: (String) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @State private var isCreating = false
    @Namespace private var transitions

    private static let newSquabbleSource = "newSquabble"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !pinned.isEmpty {
                    card(pinned, title: Text("Pinned", comment: "Squabbles list: header above the squabbles the user pinned."))
                }
                if !others.isEmpty {
                    card(others, title: pinned.isEmpty ? nil : Text("Everything else", comment: "Squabbles list: header above the squabbles that aren't pinned, when some are."))
                }
                if !groups.archivedGroups.isEmpty {
                    card(groups.archivedGroups, title: Text("Archived", comment: "Squabbles list: header above archived squabbles."))
                }
            }
            .animation(SquabbleRow.reorder, value: pinned.map(\.id) + others.map(\.id) + groups.archivedGroups.map(\.id))
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text("Squabbles", comment: "Home: title of the tile listing the user's squabbles."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
                Button {
                    isCreating = true
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(.white)
                }
                .disabled(session.profile == nil)
                .accessibilityLabel("New squabble")
            }
            .matchedTransitionSource(id: Self.newSquabbleSource, in: transitions)
        }
        .sheet(isPresented: $isCreating) {
            if let profile = session.profile {
                NewSquabbleView(creator: profile, currencyCode: currencyCode, onCreate: onCreated)
                    .presentationBackground(Color.backdropDeep)
                    .tint(.white)
                    .navigationTransition(.zoom(sourceID: Self.newSquabbleSource, in: transitions))
            }
        }
    }

    /// In the order they were pinned is less useful than activity, so both cards sort the same.
    private var pinned: [SquabbleGroup] {
        groups.openGroups.filter { preferences.isPinned($0.id) }
    }

    private var others: [SquabbleGroup] {
        groups.openGroups.filter { !preferences.isPinned($0.id) }
    }

    private func pinButton(for group: SquabbleGroup) -> some View {
        let isPinned = preferences.isPinned(group.id)
        return Button {
            do {
                try preferences.setPinned(!isPinned, groupID: group.id, keeping: Set(groups.groups.map(\.id)))
            } catch {
                AppLog.error(error, "Pinning from the squabbles list failed")
            }
        } label: {
            if isPinned {
                Label {
                    Text("Unpin from favourites", comment: "Squabble info: takes the squabble out of the pinned ones at the top of the list.")
                } icon: {
                    Image(systemName: "pin.slash")
                }
            } else {
                Label {
                    Text("Pin to favourites", comment: "Squabble info: keeps the squabble at the top of the full list.")
                } icon: {
                    Image(systemName: "pin")
                }
            }
        }
    }

    private func card(_ list: [SquabbleGroup], title: Text?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SquabbleSectionHeader(title)
            }
            LazyVStack(spacing: 0) {
                ForEach(list) { group in
                    NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                        SquabbleRow(group: group, secondaryOpacity: 0.8)
                    }
                    .buttonStyle(.plain)
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                    .contextMenu {
                        if !group.isArchived { pinButton(for: group) }
                    }
                    .transition(SquabbleRow.arrival)
                }
            }
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }
}
