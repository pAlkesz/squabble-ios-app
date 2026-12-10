import SwiftUI

/// The People tab (docs/specs/people.md, "The People screen"): everyone the user has squabbled
/// with, like a conversation list. Pinned people first, then everyone else, each by their latest
/// shared activity; above them a strip with what's owed either way, which filters the list to
/// those people, as does the bar's filter menu (`BalanceFilterMenu`, Unsettled too). Rows push the
/// person's page; a long press pins, settles up and reminds without opening it. Cards like the
/// squabbles list's rather than a `List`, whose rows can only fade between sections, not move
/// (so no swipe actions). Costs no reads of its own: the balances come from the squabbles home
/// already listens to (a nudge reads what a person's page would, for its level).
struct PeopleView: View {
    @Environment(PeopleStore.self) private var people
    @Environment(GroupsStore.self) private var groups
    @Environment(RatesStore.self) private var rates
    @Environment(PreferencesStore.self) private var preferences
    @Environment(AuthSession.self) private var session
    @State private var query = ""
    @State private var isSearchActive = false
    @FocusState private var isSearchFocused: Bool
    @State private var pageWidth: CGFloat = 0
    @State private var filter: BalanceFilter?
    @State private var settlingUp: Person?
    /// What went on with the person a long press acts on, for their nudges' levels.
    @State private var history = PersonHistory()
    @State private var historyPersonID: String?
    @State private var toast: SquabbleToast?

    var body: some View {
        // Filling the page either way: a scroll view around the placeholder would size it to
        // its content, not the screen.
        ZStack {
            Group {
                if people.hasLoaded, peopleList.isEmpty {
                    empty
                        .transition(.opacity)
                } else if people.hasLoaded {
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
        .onChange(of: peopleList.filter == nil) { _, isCleared in
            if isCleared { filter = nil }
        }
        .animation(.snappy, value: peopleList.isEmpty)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                searchField
            }
            .sharedBackgroundVisibility(.hidden)
            // The filter and the ✕ take turns in one slot, so the bar morphs one into the other.
            ToolbarItem(placement: .topBarTrailing) {
                if isSearchActive {
                    SearchCloseButton(text: $query, isActive: $isSearchActive, isFocused: $isSearchFocused)
                } else {
                    BalanceFilterMenu(filter: $filter, available: peopleList.availableFilters)
                }
            }
        }
        .squabbleToast($toast)
        .sheet(item: $settlingUp) { person in
            if let uid = session.user?.id {
                PersonSettleUpSheet(
                    person: person,
                    shares: standing(of: person.id)?.shares ?? [],
                    uid: uid,
                    onRemind: { groupID, amount in
                        Task {
                            await history.loaded()
                            history.remind(person.id, of: amount, in: groupID, by: uid)
                        }
                    }
                ) { groupID, from, to, amount in
                    history.record(from: from, to: to, amount: amount, in: groupID, by: uid, with: person.id)
                }
                .presentationBackground(Color.backdropDeep)
            }
        }
    }

    private var list: some View {
        let peopleList = peopleList
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if peopleList.owedCount + peopleList.owingCount > 0 {
                    strip(peopleList)
                        .transition(.opacity)
                }
                if !peopleList.pinned.isEmpty {
                    card(peopleList.pinned, title: Text("Pinned", comment: "Squabbles list: header above the squabbles the user pinned."))
                }
                if !peopleList.others.isEmpty {
                    card(peopleList.others, title: peopleList.pinned.isEmpty ? nil : Text("Everyone else", comment: "People: header above the people who aren't pinned, when some are."))
                }
            }
            .animation(SquabbleRow.reorder, value: peopleList.pinned.map(\.id) + peopleList.others.map(\.id))
            // A debt arriving or going brings a tile in or out, live.
            .animation(.snappy, value: [peopleList.owedCount > 0, peopleList.owingCount > 0])
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollDismissesKeyboard(.immediately)
    }

    /// As `SquabbleListCard`: one card of rows, each pushing the person's page, with a long-press
    /// menu.
    private func card(_ entries: [PeopleList.Entry], title: Text? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SquabbleSectionHeader(title)
            }
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    NavigationLink(value: HomeRoute.person(id: entry.id)) {
                        PersonRow(entry: entry)
                    }
                    .buttonStyle(.plain)
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                    .contextMenu {
                        pinButton(for: entry.person)
                        if entry.direction != .square {
                            settleUpButton(for: entry.person)
                        }
                        if entry.direction == .owesYou {
                            remindButton(for: entry.person)
                        }
                    }
                    .transition(SquabbleRow.arrival)
                }
            }
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private var searchField: some View {
        ToolbarSearchField(
            text: $query,
            isActive: $isSearchActive,
            activePrompt: Text("Name or @handle", comment: "Add people sheet: placeholder of the search field."),
            width: ToolbarSearchField.width(in: pageWidth, besideItems: 1),
            isFocused: $isSearchFocused
        )
    }

    /// Everyone matching, pinned first when nothing's typed yet, ignoring the strip's filter.
    private var searchResults: some View {
        let results = PeopleList(
            people: people.people,
            groups: groups.groups,
            uid: session.user?.id ?? "",
            pinnedIDs: Set(preferences.preferences.pinnedPersonIDs),
            query: query,
            homeCurrencyCode: preferences.homeCurrencyCode,
            rates: rates.rates
        )
        let entries = results.pinned + results.others
        return ZStack {
            if entries.isEmpty {
                SquabblePlaceholder(
                    systemImage: "magnifyingglass",
                    title: Text("Nobody by that name", comment: "People: title in place of the results when a search finds no one."),
                    message: Text("Suspicious. Try their @handle.", comment: "People: line under the title when a search finds no one."),
                    isCompact: true
                )
            } else {
                searchResultsList(entries)
            }
        }
    }

    private func searchResultsList(_ entries: [PeopleList.Entry]) -> some View {
        ScrollView {
            card(entries)
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollDismissesKeyboard(.immediately)
    }

    // MARK: - The strip

    private func strip(_ peopleList: PeopleList) -> some View {
        HStack(spacing: 10) {
            if peopleList.owedCount > 0 {
                tile(
                    .owedToYou,
                    title: Text("Owed to you", comment: "People: the strip's side with what everyone owes the user; tapping it shows only them."),
                    total: peopleList.owedTotal,
                    entries: peopleList.owed,
                    isSelected: peopleList.filter == .owedToYou
                )
            }
            if peopleList.owingCount > 0 {
                tile(
                    .youOwe,
                    title: Text("You owe", comment: "People: header over the people the user owes."),
                    total: peopleList.owingTotal,
                    entries: peopleList.owing,
                    isSelected: peopleList.filter == .youOwe
                )
            }
        }
        // Both tiles as tall as the taller one.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ side: BalanceFilter, title: Text, total: HomeTotal, entries: [PeopleList.Entry], isSelected: Bool) -> some View {
        PeopleBalanceTile(
            title: title,
            total: total,
            entries: entries,
            color: side == .owedToYou ? .backdropTop : .balanceRedTop,
            wash: side == .owedToYou ? .accent : .balanceRedHigh,
            rates: rates.rates,
            isSelected: isSelected
        ) {
            withAnimation(.snappy) { filter = isSelected ? nil : side }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(Text("Shows only these people", comment: "People: VoiceOver hint on a side of the strip, which filters the list."))
        .sensoryFeedback(.selection, trigger: isSelected)
        // The other tile makes room as this one grows in, or takes its place as it goes.
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }

    // MARK: - Actions

    private func pinButton(for person: Person) -> some View {
        let isPinned = preferences.isPinned(person: person.id)
        return Button {
            do {
                try preferences.setPinned(!isPinned, personID: person.id, keeping: Set(people.people.map(\.id)))
            } catch {
                AppLog.error(error, "Pinning a person failed")
            }
        } label: {
            if isPinned {
                Label {
                    Text("Unpin from favourites", comment: "Squabble info: takes the squabble out of the pinned ones at the top of the list.")
                } icon: {
                    Image(systemName: "pin.slash.fill")
                }
            } else {
                Label {
                    Text("Pin to favourites", comment: "Squabble info: keeps the squabble at the top of the full list.")
                } icon: {
                    Image(systemName: "pin.fill")
                }
            }
        }
        .tint(.avatarIndigo)
    }

    private func settleUpButton(for person: Person) -> some View {
        Button {
            prepareHistory(for: person.id)
            settlingUp = person
        } label: {
            Label {
                Text("Settle up", comment: "Squabble: button that opens the settle-up sheet.")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
        }
        .tint(.accent)
    }

    /// Sends at once: a long press and a tap are deliberate enough.
    private func remindButton(for person: Person) -> some View {
        Button {
            prepareHistory(for: person.id)
            remindAll(person)
        } label: {
            Label {
                Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat.")
            } icon: {
                Image(systemName: "bell.fill")
            }
        }
        .tint(.balanceAmberHigh)
    }

    /// Starts reading what went on with them, which the nudges' levels need.
    private func prepareHistory(for personID: String) {
        guard let uid = session.user?.id else { return }
        if historyPersonID != personID {
            history = PersonHistory()
            historyPersonID = personID
        }
        history.startLoading(groupIDs: sharedGroupIDs(with: personID), uid: uid, personID: personID)
    }

    private func remindAll(_ person: Person) {
        guard let uid = session.user?.id else { return }
        let shares = owedShares(of: person.id)
        let history = history
        Task {
            await history.loaded()
            for share in shares {
                history.remind(person.id, of: share.amount, in: share.groupID, by: uid)
            }
            toast = SquabbleToast(
                title: LocalizedStringResource("Nudged in ^[\(shares.count) squabble](inflect: true)", comment: "Person page: toast after reminding the person in every squabble where they owe the user; how many."),
                systemImage: "bell.fill"
            )
        }
    }

    // MARK: - Data

    private var empty: some View {
        SquabblePlaceholder(
            systemImage: "person.2",
            title: Text("No people yet", comment: "People: title when the user hasn't squabbled with anyone."),
            message: Text("Share a squabble with someone and they'll turn up here. Friendship, but with receipts.", comment: "People: message when the user hasn't squabbled with anyone.")
        )
    }

    private var peopleList: PeopleList {
        PeopleList(
            people: people.people,
            groups: groups.groups,
            uid: session.user?.id ?? "",
            pinnedIDs: Set(preferences.preferences.pinnedPersonIDs),
            filter: filter,
            homeCurrencyCode: preferences.homeCurrencyCode,
            rates: rates.rates
        )
    }

    private func standing(of personID: String) -> PersonStanding? {
        PersonStanding.standings(
            groups: groups.groups,
            uid: session.user?.id ?? "",
            homeCurrencyCode: preferences.homeCurrencyCode,
            rates: rates.rates
        )[personID]
    }

    private func owedShares(of personID: String) -> [PersonStanding.Share] {
        standing(of: personID)?.shares.filter { $0.amount.minorUnits > 0 } ?? []
    }

    private func sharedGroupIDs(with personID: String) -> [String] {
        guard let uid = session.user?.id else { return [] }
        return groups.groups
            .filter { $0.memberIds.contains(uid) && $0.memberIds.contains(personID) }
            .map(\.id)
            .sorted()
    }
}
