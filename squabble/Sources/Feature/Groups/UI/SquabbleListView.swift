import SwiftUI

/// Every squabble the user is in, and invitations to others, most recent first, laid out like Revolut's
/// conversation list: cards of big pictures with the date on the right; pinned ones in their own
/// card at the top. Archived ones live on the account page instead (`ArchivedSquabblesView`),
/// so this stays the squabbles still going. The Squabbles tab's root; home's tile leads here.
/// Long-pressing one pins or unpins it. The search field shows matches by name over the page. Its `+` presents the create sheet from this page, so the
/// sheet zooms out of this page's own toolbar button.
struct SquabbleListView: View {
    let currencyCode: String
    let onCreated: (String) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @State private var isCreating = false
    @State private var query = ""
    @State private var isSearchActive = false
    @State private var filter: BalanceFilter?
    @FocusState private var isSearchFocused: Bool
    @State private var pageWidth: CGFloat = 0
    @Namespace private var transitions

    private static let newSquabbleSource = "newSquabble"

    var body: some View {
        // Filling the page either way: a scroll view around the placeholder would size it to
        // its content, not the screen. Nothing until the first answer, so it doesn't flash.
        ZStack {
            Group {
                if groups.hasLoaded, pinned.isEmpty, others.isEmpty {
                    empty
                        .transition(.opacity)
                } else if groups.hasLoaded {
                    list
                        .transition(.opacity)
                }
            }
            .blurredUnderSearch(isSearchActive)
            if isSearchActive {
                SearchResultsLayer { searchResults }
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { pageWidth = $0 }
        // Nobody left on that side: back to everything, so the menu and icon don't claim a filter.
        .onChange(of: activeFilter == nil) { _, isCleared in
            if isCleared { filter = nil }
        }
        .animation(.snappy, value: pinned.isEmpty && others.isEmpty)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Leading rather than principal, so it can reach from the edge to the buttons or ✕.
            ToolbarItem(placement: .topBarLeading) {
                ToolbarSearchField(
                    text: $query,
                    isActive: $isSearchActive,
                    activePrompt: Text("Squabble name", comment: "Squabbles list: placeholder of the search field once focused; squabbles are found by name."),
                    width: ToolbarSearchField.width(in: pageWidth, besideItems: isSearchActive ? 1 : 2),
                    isFocused: $isSearchFocused
                )
            }
            .sharedBackgroundVisibility(.hidden)

            // The filter and the ✕ take turns in one slot, so the bar morphs one into the other.
            ToolbarItem(placement: .topBarTrailing) {
                if isSearchActive {
                    SearchCloseButton(text: $query, isActive: $isSearchActive, isFocused: $isSearchFocused)
                } else {
                    BalanceFilterMenu(filter: $filter, available: availableFilters)
                }
            }
            if !isSearchActive {
                // Their own glass each: filtering and creating have nothing to do with each other.
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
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

    /// Everything still going that matches, invitations included, by latest activity.
    private var searchResults: some View {
        let results = SquabbleListEntry.merging(groups.openGroups, groups.invitations)
            .filter { SquabbleSearch.matches($0.name, query: query) }
        return ZStack {
            if results.isEmpty {
                SquabblePlaceholder(
                    systemImage: "magnifyingglass",
                    title: Text("No squabble by that name", comment: "Squabbles list: title in place of the results when a search finds nothing."),
                    message: Text("Peaceful, for once. Enjoy it while it lasts.", comment: "Squabbles list: line under the title when a search finds nothing."),
                    isCompact: true
                )
            } else {
                ScrollView {
                    SquabbleListCard(entries: results) {
                        pinButton(for: $0)
                    }
                    .padding(16)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollDismissesKeyboard(.immediately)
            }
        }
    }

    /// In the order they were pinned is less useful than activity, so both cards sort the same.
    private var pinned: [SquabbleGroup] {
        filtered.filter { preferences.isPinned($0.id) }
    }

    /// Invitations sit among them by when they arrived; they can't be pinned, and have no
    /// balance, so a filter leaves them out.
    private var others: [SquabbleListEntry] {
        SquabbleListEntry.merging(
            filtered.filter { !preferences.isPinned($0.id) },
            activeFilter == nil ? groups.invitations : []
        )
    }

    private var filtered: [SquabbleGroup] {
        guard let activeFilter else { return groups.openGroups }
        return groups.openGroups.filter { activeFilter.matches(balance(in: $0)) }
    }

    /// The filter, unless nothing is on that side any more.
    private var activeFilter: BalanceFilter? {
        BalanceFilter.effective(filter, balances: groups.openGroups.map(balance(in:)))
    }

    private var availableFilters: Set<BalanceFilter> {
        let balances = groups.openGroups.map(balance(in:))
        return Set(BalanceFilter.allCases.filter { option in balances.contains(where: option.matches) })
    }

    private func balance(in group: SquabbleGroup) -> Int64 {
        group.balance(of: session.user?.id ?? "").minorUnits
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
