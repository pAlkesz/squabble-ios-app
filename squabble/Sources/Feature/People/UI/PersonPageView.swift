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
    @Injected(\.settlementRepository) private var settlementRepository
    @Injected(\.reminderRepository) private var reminderRepository
    @Injected(\.groupPaymentRepository) private var paymentCopies
    @Injected(\.inviteRepository) private var invites
    @State private var history = PersonHistory()
    /// Their details as a shared squabble holds them; `nil` until it answers, or with none shared.
    @State private var methods: [PaymentMethod]?
    @State private var isSettlingUp = false
    @State private var isConfirmingReminders = false
    @State private var isCreatingSquabble = false
    @State private var toast: SquabbleToast?

    private static let historyLimit = 10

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
                standingLine(person)
                actions(person)
                paymentDetails
                sharedSquabbles(person)
                historySection(person)
                if let standing, standing.shares.contains(where: { $0.amount.minorUnits != 0 }) {
                    PlanFootnote()
                }
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private func header(_ person: Person) -> some View {
        VStack(spacing: 6) {
            AvatarView(person.avatar, size: 96)
                .padding(.bottom, 8)
            Text(verbatim: person.displayName)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
            if let handle = person.handle {
                Text(verbatim: handle.description)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            if let habit {
                PaymentHabitBadge(habit: habit)
                    .padding(.top, 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .animation(.snappy, value: habit)
    }

    private func actions(_ person: Person) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if standing?.shares.contains(where: { $0.amount.minorUnits != 0 }) == true {
                    SquabbleGlassButton(
                        title: LocalizedStringResource("Settle up", comment: "Settle up: the composer's button and the title of its sheet."),
                        systemImage: "checkmark.circle",
                        kind: .prominent
                    ) { isSettlingUp = true }
                }
                if !owedShares.isEmpty {
                    SquabbleGlassButton(
                        title: LocalizedStringResource("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat."),
                        systemImage: "bell.fill"
                    ) { isConfirmingReminders = true }
                }
            }
            SquabbleGlassButton(
                title: LocalizedStringResource("Squabble with them", comment: "Person page: button that starts a new squabble with just the user and the person."),
                systemImage: "plus.bubble.fill"
            ) { isCreatingSquabble = true }
        }
    }

    @ViewBuilder
    private var paymentDetails: some View {
        if let methods, !methods.isEmpty {
            SettlePaymentDetails(
                methods: methods,
                amount: nil,
                title: Text("Their payment details", comment: "Person page: header over the person's bank accounts and payment links.")
            )
        }
    }

    @ViewBuilder
    private func historySection(_ person: Person) -> some View {
        if history.hasLoaded {
            VStack(alignment: .leading, spacing: 8) {
                SquabbleSectionHeader(Text("History", comment: "Person page: header over the payments and reminders between the user and the person."))
                VStack(spacing: 0) {
                    if history.payments.isEmpty {
                        Text("No money has changed hands yet. Give it time.", comment: "Person page: History when no payment has gone between the user and the person.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    } else {
                        ForEach(history.payments.prefix(Self.historyLimit)) { payment in
                            NavigationLink(value: HomeRoute.squabble(id: payment.groupID)) {
                                historyRow(payment, person: person)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if history.nudgesSent + history.nudgesReceived > 0 {
                        nudgeLine
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                }
                .padding(.vertical, 8)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            }
            .transition(.opacity)
        }
    }

    private func historyRow(_ payment: PersonHistory.Payment, person: Person) -> some View {
        let settlement = payment.settlement
        let amount = Text(verbatim: settlement.amount.formatted()).fontWeight(.semibold)
        let groupName = groups.group(id: payment.groupID)?.name
        return HStack(spacing: 14) {
            Image(systemName: settlement.to == personID ? "arrow.up.right" : "arrow.down.left")
                .font(.body.weight(.semibold))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.1), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if settlement.to == personID {
                        Text("You paid \(person.displayName) \(amount)", comment: "Person page, History: the user paid the person; their name, then the amount.")
                    } else {
                        Text("\(person.displayName) paid you \(amount)", comment: "Person page, History: the person paid the user; their name, then the amount.")
                    }
                }
                .lineLimit(1)
                Text(verbatim: [groupName, BillText.day(settlement.date)].compactMap(\.self).joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(.rect)
    }

    private var nudgeLine: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.fill")
                .foregroundStyle(.white.opacity(0.6))
                .accessibilityHidden(true)
            nudgeText
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private var nudgeText: Text {
        let sent = history.nudgesSent
        let received = history.nudgesReceived
        if received == 0 {
            return Text("You’ve nudged them ^[\(sent) time](inflect: true).", comment: "Person page, History: how many reminders the user sent them; they sent none.")
        }
        if sent == 0 {
            return Text("They’ve nudged you ^[\(received) time](inflect: true).", comment: "Person page, History: how many reminders they sent the user; the user sent none.")
        }
        return Text("You’ve nudged them ^[\(sent) time](inflect: true), they’ve nudged you ^[\(received) time](inflect: true).", comment: "Person page, History: how many reminders went each way; the user's count, then the person's.")
    }

    @ViewBuilder
    private func standingLine(_ person: Person) -> some View {
        let name = person.displayName
        VStack(spacing: 4) {
            switch standing?.direction ?? .square {
            case .owesYou:
                Text("\(name) owes you", comment: "Person page: above the total the person owes the user; their name.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                amount
            case .youOwe:
                Text("You owe \(name)", comment: "Person page: above the total the user owes the person; their name.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                amount
            case .square:
                Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing.")
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text("Nobody owes anybody. Suspicious, but nice.", comment: "Person page: under All square when the user and the person are even.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var amount: some View {
        if let standing {
            Text(verbatim: standing.total.magnitudeText)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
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
                    ForEach(shares) { share in
                        if let group = groups.group(id: share.groupID) {
                            NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                                shareRow(group: group, amount: share.amount)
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

    private func shareRow(group: SquabbleGroup, amount: Money) -> some View {
        let mood = BalanceMood(balances: [amount], rates: rates.rates)
        let magnitude = Text(verbatim: Money(minorUnits: abs(amount.minorUnits), currencyCode: amount.currencyCode).formatted())
            .fontWeight(.semibold)
            .foregroundStyle(mood.palette.top)
        return HStack(spacing: 14) {
            SquabbleImageView(group.image, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: group.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Group {
                    if amount.minorUnits > 0 {
                        Text("Owes you \(magnitude)", comment: "Person page: in this squabble, the person owes the user; the amount.")
                    } else if amount.minorUnits < 0 {
                        Text("You owe \(magnitude)", comment: "The user's balance in a squabble: what they owe altogether.")
                    } else {
                        Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing.")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            if amount.minorUnits != 0 {
                BalanceRowTint(mood: mood)
            }
        }
        .contentShape(.rect)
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
        let settlement = Settlement(id: settlementRepository.newSettlementID(in: groupID), from: from, to: to, amount: amount, recordedBy: uid)
        do {
            try settlementRepository.add(settlement, in: groupID)
            history.add(settlement, in: groupID, uid: uid, personID: personID)
        } catch {
            AppLog.error(error, "Recording a settlement failed")
        }
    }

    /// As a squabble's own Remind: a little pettier than the user's last nudge to them there.
    private func remind(in groupID: String, of amount: Money, by uid: String) {
        let reminder = Reminder(
            id: reminderRepository.newReminderID(in: groupID),
            to: personID,
            amountMinor: amount.minorUnits,
            currencyCode: amount.currencyCode,
            level: history.nextLevel(from: uid, to: personID, in: groupID),
            createdBy: uid,
            createdAt: .now
        )
        do {
            try reminderRepository.add(reminder, in: groupID)
            history.add(reminder, in: groupID)
        } catch {
            AppLog.error(error, "Sending a reminder failed")
        }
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
