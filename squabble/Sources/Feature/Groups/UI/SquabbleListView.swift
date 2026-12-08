import SwiftUI

/// Every squabble the user is in, and invitations to others, most recent first, laid out like Revolut's
/// conversation list: cards of big pictures with the date on the right; pinned ones in their own
/// card at the top. Archived ones live on the account page instead (`ArchivedSquabblesView`),
/// so this stays the squabbles still going. The Squabbles tab's root; home's tile leads here.
/// Long-pressing one pins or unpins it. The search field filters both cards by name. Its `+` presents the create sheet from this page, so the
/// sheet zooms out of this page's own toolbar button.
struct SquabbleListView: View {
    let currencyCode: String
    let onCreated: (String) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @State private var isCreating = false
    @State private var query = ""
    @Namespace private var transitions

    private static let newSquabbleSource = "newSquabble"

    var body: some View {
        // Filling the page either way: a scroll view around the placeholder would size it to
        // its content, not the screen. Nothing until the first answer, so it doesn't flash.
        ZStack {
            if groups.hasLoaded, pinned.isEmpty, others.isEmpty, !isSearching {
                empty
                    .transition(.opacity)
            } else if groups.hasLoaded {
                list
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.snappy, value: pinned.isEmpty && others.isEmpty && !isSearching)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ToolbarSearchField(
                    text: $query,
                    prompt: Text("Search squabbles", comment: "Squabbles list: placeholder of the search field over the list.")
                )
            }
            .sharedBackgroundVisibility(.hidden)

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

    private var empty: some View {
        SquabblePlaceholder(
            systemImage: "bubble.left.and.bubble.right",
            title: Text("No squabbles yet", comment: "Home: title when the user has no squabbles."),
            message: Text("Suspiciously peaceful around here. Nobody owes anybody anything… yet.", comment: "Home: message when the user has no squabbles.")
        ) {
            Button {
                isCreating = true
            } label: {
                Label {
                    Text("Start a squabble", comment: "Home: button in the empty squabbles tile that opens the create sheet.")
                } icon: {
                    Image(systemName: "plus")
                }
            }
            .buttonStyle(.squabblePrimary)
            .frame(maxWidth: 240)
            .disabled(session.profile == nil)
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !pinned.isEmpty {
                    SquabbleListCard(groups: pinned, title: Text("Pinned", comment: "Squabbles list: header above the squabbles the user pinned.")) {
                        pinButton(for: $0)
                    }
                }
                if !others.isEmpty {
                    SquabbleListCard(entries: others, title: pinned.isEmpty ? nil : Text("Everything else", comment: "Squabbles list: header above the squabbles that aren't pinned, when some are.")) {
                        pinButton(for: $0)
                    }
                }
                if isSearching, pinned.isEmpty, others.isEmpty {
                    Text("No squabble by that name. Peaceful, for once.", comment: "Squabbles list: in place of the list when a search finds nothing.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 16)
                }
            }
            .animation(SquabbleRow.reorder, value: pinned.map(\.id) + others.map(\.id))
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollDismissesKeyboard(.immediately)
    }

    /// In the order they were pinned is less useful than activity, so both cards sort the same.
    private var pinned: [SquabbleGroup] {
        groups.openGroups.filter { preferences.isPinned($0.id) && SquabbleSearch.matches($0.name, query: query) }
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Invitations sit among them by when they arrived; they can't be pinned.
    private var others: [SquabbleListEntry] {
        SquabbleListEntry.merging(groups.openGroups.filter { !preferences.isPinned($0.id) }, groups.invitations)
            .filter { SquabbleSearch.matches($0.name, query: query) }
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
}
