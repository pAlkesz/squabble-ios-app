import FactoryKit
import SwiftUI

/// A person's page, pushed from the People tab (docs/specs/people.md, "A person's page"): who
/// they are and how they pay up, where the user stands with them across every open squabble they
/// share, settling up or nudging them about all of it at once, their payment details, those
/// squabbles with the amount in each, and what's gone between the two. The backdrop glows in the
/// mood of the total with them.
struct PersonPageView: View {
    let personID: String

    @Environment(PeopleStore.self) private var people
    @Environment(GroupsStore.self) private var groups
    @Environment(RatesStore.self) private var rates
    @Environment(PreferencesStore.self) private var preferences
    @Environment(AuthSession.self) private var session
    @Environment(\.openSquabble) private var openSquabble
    @Injected(\.groupPaymentRepository) private var paymentCopies
    @Injected(\.inviteRepository) private var invites
    @State private var history = PersonHistory()
    /// Their details as a shared squabble holds them; `nil` until it answers, or with none shared.
    @State private var methods: [PaymentMethod]?
    @State private var isSettlingUp = false
    @State private var isConfirmingReminders = false
    @State private var isCreatingSquabble = false
    @State private var toast: SquabbleToast?
    /// Settle up's height, which the round Remind beside it matches.
    @State private var actionHeight: CGFloat = 50
    @Namespace private var transitions

    private static let historyLimit = 10
    private static let newSquabbleSource = "newSquabble"

    var body: some View {
        ZStack {
            if let person = people.person(id: personID) {
                page(person)
            } else if people.hasLoaded {
                gone
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationBarTitleDisplayMode(.inline)
        .background {
            CornerGlowBackdrop(palette: mood.palette)
                .animation(.smooth(duration: 1.2), value: mood)
        }
        .squabbleToast($toast)
        .toolbar {
            if let person = people.person(id: personID) {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(verbatim: person.displayName)
                            .font(.headline)
                            .lineLimit(1)
                        if let handle = person.handle {
                            Text(verbatim: handle.description)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.7))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
                    Button {
                        isCreatingSquabble = true
                    } label: {
                        Image(systemName: "plus.bubble.fill")
                            .foregroundStyle(.white)
                    }
                    .disabled(session.profile == nil)
                    .accessibilityLabel(Text("Squabble with them", comment: "Person page: button that starts a new squabble with just the user and the person."))
                }
                .matchedTransitionSource(id: Self.newSquabbleSource, in: transitions)
            }
        }
        // Again whenever the squabbles shared change, joining one say, but not on every balance.
        .task(id: sharedGroupIDs) {
            guard let uid = session.user?.id else { return }
            await history.load(groupIDs: sharedGroupIDs, uid: uid, personID: personID)
        }
        .task(id: sharedGroupIDs.first) { await observeMethods() }
        .sheet(isPresented: $isSettlingUp) {
            if let person = people.person(id: personID), let uid = session.user?.id {
                PersonSettleUpSheet(
                    person: person,
                    shares: standing?.shares ?? [],
                    uid: uid,
                    onRemind: { groupID, amount in remind(in: groupID, of: amount, by: uid) }
                ) { groupID, from, to, amount in
                    record(from: from, to: to, amount: amount, in: groupID, by: uid)
                }
                .presentationBackground(Color.backdropDeep)
            }
        }
        .sheet(isPresented: $isCreatingSquabble) {
            if let profile = session.profile, let person = people.person(id: personID) {
                NewSquabbleView(
                    creator: profile,
                    currencyCode: preferences.homeCurrencyCode,
                    name: Self.duoName(profile.displayName, person.displayName)
                ) { groupID in
                    openSquabble(groupID)
                    Task { await addWhenReady(personID, to: groupID) }
                }
                .presentationBackground(Color.backdropDeep)
                .tint(.white)
                .navigationTransition(.zoom(sourceID: Self.newSquabbleSource, in: transitions))
            }
        }
        .confirmationDialog(
            Text("Nudge them?", comment: "Person page: title of the confirmation before reminding the person in every squabble where they owe the user."),
            isPresented: $isConfirmingReminders,
            titleVisibility: .hidden
        ) {
            Button {
                remindAll()
            } label: {
                Text("Remind in ^[\(owedShares.count) squabble](inflect: true)", comment: "Person page: confirms sending one reminder in each squabble where the person owes the user; how many squabbles.")
            }
        } message: {
            Text("One nudge in each squabble where they owe you, each a little pettier than the last.", comment: "Person page: explains Remind about all of it.")
        }
    }

    private func page(_ person: Person) -> some View {
        ScrollView {
            VStack(spacing: 28) {
                header(person)
                paymentDetails
                sharedSquabbles(person)
                historySection(person)
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .safeAreaBar(edge: .bottom) { actions }
    }

    private func header(_ person: Person) -> some View {
        PersonFaceOff(me: myAvatar, person: person, lanes: lanes, habit: habit)
            .padding(.top, 8)
    }

    /// One lane each way, each totalled over the squabbles where the money goes that way: never
    /// netted against each other, since nobody pays the difference across squabbles.
    private var lanes: [PersonFaceOff.Lane] {
        let amounts = standing?.shares.map(\.amount) ?? []
        let sides: [(PersonStanding.Direction, [Money])] = [
            (.youOwe, amounts.filter { $0.minorUnits < 0 }),
            (.owesYou, amounts.filter { $0.minorUnits > 0 }),
        ]
        return sides.compactMap { direction, amounts in
            guard !amounts.isEmpty else { return nil }
            let total = HomeTotal(amounts: amounts, homeCurrencyCode: preferences.homeCurrencyCode, rates: rates.rates)
            return PersonFaceOff.Lane(direction: direction, amount: total.magnitudeText, color: total.mood(rates: rates.rates).palette.top)
        }
    }

    private var myAvatar: Avatar {
        session.profile?.avatar ?? .preset(AvatarColor.default(for: session.user?.id ?? ""))
    }

    /// At the bottom, in thumb reach however far down the page is: Settle up, and a bell to
    /// nudge them while they owe the user. Nothing at all when they're square.
    @ViewBuilder
    private var actions: some View {
        if standing?.shares.contains(where: { $0.amount.minorUnits != 0 }) == true {
            HStack(spacing: 12) {
                SquabbleGlassButton(
                    title: LocalizedStringResource("Settle up", comment: "Settle up: the composer's button and the title of its sheet."),
                    systemImage: "checkmark.circle",
                    kind: .prominent
                ) { isSettlingUp = true }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionHeight = $0 }
                if !owedShares.isEmpty {
                    Button {
                        isConfirmingReminders = true
                    } label: {
                        Image(systemName: "bell.fill")
                            .font(.body.bold())
                            .foregroundStyle(.white)
                            .frame(width: actionHeight, height: actionHeight)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.clear.interactive(), in: .circle)
                    .accessibilityLabel(Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat."))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .frame(maxWidth: 560)
        }
    }

    /// Whichever way the money goes, just in case. Said outright when they've left none, so the
    /// section doesn't look broken; hidden only before a shared squabble answers, or with none.
    @ViewBuilder
    private var paymentDetails: some View {
        let title = Text("Their payment details", comment: "Person page: header over the person's bank accounts and payment links.")
        if let methods, !methods.isEmpty {
            SettlePaymentDetails(methods: methods, amount: nil, title: title)
        } else if methods != nil {
            VStack(alignment: .leading, spacing: 8) {
                SquabbleSectionHeader(title)
                Text("None on file. How convenient.", comment: "Person page: under Their payment details when the person hasn't added any.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            }
        }
    }

    @ViewBuilder
    private func historySection(_ person: Person) -> some View {
        if history.hasLoaded {
            let entries = history.timeline(limit: Self.historyLimit)
            VStack(alignment: .leading, spacing: 8) {
                SquabbleSectionHeader(Text("History", comment: "Person page: header over the payments and reminders between the user and the person."))
                VStack(spacing: 0) {
                    if entries.isEmpty {
                        Text("No money has changed hands yet. Give it time.", comment: "Person page: History when no payment has gone between the user and the person.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    } else {
                        ForEach(entries) { entry in
                            NavigationLink(value: HomeRoute.squabble(id: entry.groupID)) {
                                PersonHistoryRow(
                                    entry: entry,
                                    person: person,
                                    group: groups.group(id: entry.groupID)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 8)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            }
            .transition(.opacity)
        }
    }

    private func sharedSquabbles(_ person: Person) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SquabbleSectionHeader(Text("Squabbles together", comment: "Person page: header over the open squabbles the user shares with the person."))
            VStack(spacing: 0) {
                let shares = standing?.shares ?? []
                if shares.isEmpty {
                    Text("No open squabbles together right now. The peace won’t last.", comment: "Person page: when the user shares no open squabble with the person.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                } else {
                    // In the shared squabbles' own order, most recently active first, as in the list.
                    ForEach(shares) { share in
                        if let group = groups.group(id: share.groupID) {
                            NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                                SquabbleRow(group: group, secondaryOpacity: 0.8, balanceWithPerson: share.amount)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private var gone: some View {
        SquabblePlaceholder(
            systemImage: "person.fill.questionmark",
            title: Text("They’re gone", comment: "Person page: title when the person is no longer on the user's People list."),
            message: Text("This person has left the building. Probably to avoid paying.", comment: "Person page: message when the person is no longer on the user's People list.")
        )
    }

    private var standing: PersonStanding? {
        guard let uid = session.user?.id else { return nil }
        return PersonStanding.standings(
            groups: groups.groups,
            uid: uid,
            homeCurrencyCode: preferences.homeCurrencyCode,
            rates: rates.rates
        )[personID]
    }

    private var sharedGroupIDs: [String] {
        guard let uid = session.user?.id else { return [] }
        return groups.groups
            .filter { $0.memberIds.contains(uid) && $0.memberIds.contains(personID) }
            .map(\.id)
            .sorted()
    }

    /// Where they owe the user, at the plan's amount, in the squabble's currency.
    private var owedShares: [PersonStanding.Share] {
        standing?.shares.filter { $0.amount.minorUnits > 0 } ?? []
    }

    private var habit: PaymentHabit? {
        guard let uid = session.user?.id else { return nil }
        let owed = Dictionary(uniqueKeysWithValues: (standing?.shares ?? []).map { ($0.groupID, $0.amount.minorUnits) })
        return history.habit(uid: uid, personID: personID, owed: owed)
    }

    private func observeMethods() async {
        guard let groupID = sharedGroupIDs.first else {
            methods = nil
            return
        }
        do {
            for try await copies in paymentCopies.paymentMethods(in: groupID) {
                methods = copies[personID] ?? []
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Payment details listener failed")
        }
    }

    private func record(from: String, to: String, amount: Money, in groupID: String, by uid: String) {
        history.record(from: from, to: to, amount: amount, in: groupID, by: uid, with: personID)
    }

    private func remind(in groupID: String, of amount: Money, by uid: String) {
        history.remind(personID, of: amount, in: groupID, by: uid)
    }

    private func remindAll() {
        guard let uid = session.user?.id else { return }
        for share in owedShares {
            remind(in: share.groupID, of: share.amount, by: uid)
        }
        toast = SquabbleToast(
            title: LocalizedStringResource("Nudged in ^[\(owedShares.count) squabble](inflect: true)", comment: "Person page: toast after reminding the person in every squabble where they owe the user; how many."),
            systemImage: "bell.fill"
        )
    }

    /// Once the new squabble has reached the server, which `addMember` needs: they're on the
    /// People list, so they go straight in. Gives up after a while offline; they can still be
    /// added from the squabble.
    private func addWhenReady(_ personID: String, to groupID: String) async {
        for _ in 0..<120 {
            if let group = groups.group(id: groupID), !group.isAwaitingServer {
                do {
                    _ = try await invites.addMember(personID, to: groupID)
                } catch {
                    AppLog.error(error, "Adding a person to their new squabble failed")
                }
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    /// "Emma & Anna": first names, so it fits.
    static func duoName(_ mine: String, _ theirs: String) -> String {
        let first = { (name: String) in name.split(separator: " ").first.map(String.init) ?? name }
        return String(localized: "\(first(mine)) & \(first(theirs))", comment: "Person page: the name a new squabble with the person starts with; the user's first name, then theirs.")
    }

    private var mood: BalanceMood {
        standing?.total.mood(rates: rates.rates) ?? BalanceMood(balances: [], rates: rates.rates)
    }
}
