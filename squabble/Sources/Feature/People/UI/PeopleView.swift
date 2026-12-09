import SwiftUI

/// The People tab (docs/specs/people.md, "The People screen"): everyone the user has squabbled
/// with, like a conversation list. Pinned people first, then everyone else, each by their latest
/// shared activity; above them a strip with what's owed either way, which filters the list to
/// those people. Rows push the person's page; swipes and a long press pin, settle up and remind
/// without opening it. A `List`, because swipe actions only exist there. Costs no reads of its
/// own: the balances come from the squabbles home already listens to (a swipe that nudges reads
/// what a person's page would, for the nudge's level).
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
    @State private var filter: PeopleList.Filter?
    @State private var settlingUp: Person?
    @State private var reminding: Person?
    /// What went on with the person a swipe acts on, for their nudges' levels.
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
        .animation(.snappy, value: peopleList.isEmpty)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Centred, the only slot that lets a field span the bar when nothing's beside it. The
            // ✕ shares the item rather than taking the trailing slot: moving the field between
            // slots makes it a new view, so it popped to full width instead of stretching.
            ToolbarItem(placement: .principal) {
                HStack(spacing: 12) {
                    searchField
                    if isSearchActive {
                        SearchCloseButton(text: $query, isActive: $isSearchActive, isFocused: $isSearchFocused)
                            .frame(width: 44, height: 44)
                            .contentShape(.circle)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
            }
            .sharedBackgroundVisibility(.hidden)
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
        .confirmationDialog(
            Text("Nudge them?", comment: "Person page: title of the confirmation before reminding the person in every squabble where they owe the user."),
            isPresented: Binding(get: { reminding != nil }, set: { if !$0 { reminding = nil } }),
            titleVisibility: .hidden,
            presenting: reminding
        ) { person in
            Button {
                remindAll(person)
            } label: {
                Text("Remind in ^[\(owedShares(of: person.id).count) squabble](inflect: true)", comment: "Person page: confirms sending one reminder in each squabble where the person owes the user; how many squabbles.")
            }
        } message: { _ in
            Text("One nudge in each squabble where they owe you, each a little pettier than the last.", comment: "Person page: explains Remind about all of it.")
        }
    }

    private var list: some View {
        let peopleList = peopleList
        return List {
            if peopleList.owedCount + peopleList.owingCount > 0 {
                Section {
                    strip(peopleList)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            if !peopleList.pinned.isEmpty {
                Section {
                    rows(peopleList.pinned)
                } header: {
                    header(Text("Pinned", comment: "Squabbles list: header above the squabbles the user pinned."))
                }
            }
            if !peopleList.others.isEmpty {
                Section {
                    rows(peopleList.others)
                } header: {
                    if !peopleList.pinned.isEmpty {
                        header(Text("Everyone else", comment: "People: header above the people who aren't pinned, when some are."))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .listSectionSpacing(20)
        .animation(SquabbleRow.reorder, value: peopleList.pinned.map(\.id) + peopleList.others.map(\.id))
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollDismissesKeyboard(.immediately)
    }

    private var searchField: some View {
        ToolbarSearchField(
            text: $query,
            isActive: $isSearchActive,
            activePrompt: Text("Name or @handle", comment: "Add people sheet: placeholder of the search field."),
            width: ToolbarSearchField.width(in: pageWidth, besideItems: isSearchActive ? 1 : 0),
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
        List {
            Section {
                rows(entries)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 8, for: .scrollContent)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollDismissesKeyboard(.immediately)
    }

    private func header(_ title: Text) -> some View {
        // As `SquabbleSectionHeader`, without its inset: the list's header already has one.
        title
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.7))
            .accessibilityAddTraits(.isHeader)
    }

    private func rows(_ entries: [PeopleList.Entry]) -> some View {
        ForEach(entries) { entry in
            // Behind the row, so the list draws no disclosure chevron, as on the squabble rows.
            ZStack {
                NavigationLink(value: HomeRoute.person(id: entry.id)) { EmptyView() }
                    .opacity(0)
                PersonRow(entry: entry)
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.white.opacity(0.08))
            .swipeActions(edge: .leading) {
                pinButton(for: entry.person, isShort: true)
            }
            .swipeActions(edge: .trailing) {
                if entry.direction != .square {
                    settleUpButton(for: entry.person)
                }
                if entry.direction == .owesYou {
                    remindButton(for: entry.person)
                }
            }
            .contextMenu {
                pinButton(for: entry.person, isShort: false)
                if entry.direction != .square {
                    settleUpButton(for: entry.person)
                }
                if entry.direction == .owesYou {
                    remindButton(for: entry.person)
                }
            }
        }
    }

    // MARK: - The strip

    private func strip(_ peopleList: PeopleList) -> some View {
        HStack(spacing: 10) {
            if peopleList.owedCount > 0 {
                chip(
                    .owesYou,
                    title: Text("Owed to you", comment: "People: the strip's side with what everyone owes the user; tapping it shows only them."),
                    total: peopleList.owedTotal,
                    isSelected: peopleList.filter == .owesYou
                )
            }
            if peopleList.owingCount > 0 {
                chip(
                    .youOwe,
                    title: Text("You owe", comment: "People: header over the people the user owes."),
                    total: peopleList.owingTotal,
                    isSelected: peopleList.filter == .youOwe
                )
            }
        }
    }

    private func chip(_ side: PeopleList.Filter, title: Text, total: HomeTotal, isSelected: Bool) -> some View {
        Button {
            withAnimation(.snappy) { filter = isSelected ? nil : side }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(verbatim: total.magnitudeText)
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(total.mood(rates: rates.rates).palette.top)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.white.opacity(isSelected ? 0.2 : 0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
                        .strokeBorder(.white.opacity(0.6), lineWidth: 1.5)
                }
            }
            .contentShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(Text("Shows only these people", comment: "People: VoiceOver hint on a side of the strip, which filters the list."))
        .sensoryFeedback(.selection, trigger: isSelected)
    }

    // MARK: - Actions

    private func pinButton(for person: Person, isShort: Bool) -> some View {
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
                    isShort
                        ? Text("Unpin", comment: "People: swipe action that takes a person out of the pinned ones.")
                        : Text("Unpin from favourites", comment: "Squabble info: takes the squabble out of the pinned ones at the top of the list.")
                } icon: {
                    Image(systemName: "pin.slash.fill")
                }
            } else {
                Label {
                    isShort
                        ? Text("Pin", comment: "People: swipe action that keeps a person at the top of the list.")
                        : Text("Pin to favourites", comment: "Squabble info: keeps the squabble at the top of the full list.")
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

    private func remindButton(for person: Person) -> some View {
        Button {
            prepareHistory(for: person.id)
            reminding = person
        } label: {
            Label {
                Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat.")
            } icon: {
                Image(systemName: "bell.fill")
            }
        }
        .tint(.balanceAmberHigh)
    }

    /// Starts reading what went on with them, which the nudges' levels need, as the swipe lands.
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
