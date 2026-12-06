import FactoryKit
import SwiftUI

/// Opened from the picture in a squabble's bar, laid out like Revolut's group settings: the
/// picture, name and invite link; Invite, Edit and Currency tiles; what's been spent; the
/// latest bills and payments; the members and where they stand; then pinning, the invite link
/// reset, reporting, and leaving, archiving or deleting (docs/specs/groups.md, "Info page").
struct SquabbleInfoView: View {
    let groupID: String

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @Environment(RatesStore.self) private var rates
    @Environment(\.closeSquabble) private var closeSquabble
    @Injected(\.inviteRepository) private var invites
    @Injected(\.groupCurrencyService) private var currencyService
    @Injected(\.connectivityMonitor) private var connectivity
    @State private var transactions: SquabbleTransactions
    @State private var isTitleInBar = false
    @State private var expandedMemberIDs: Set<String> = []
    @State private var showsAllMembers = false
    @State private var isAddingPeople = false
    @State private var isEditing = false
    @State private var isPickingCurrency = false
    @State private var isChangingCurrency = false
    @State private var isReporting = false
    @State private var isSettlingUp = false
    @State private var settleUpCreditor: String?
    @State private var isShowingSettledStamp = false
    @State private var openTransaction: SquabbleTransactions.Item?
    @State private var confirming: Confirmation?
    @State private var failure: Failure?
    @State private var toast: SquabbleToast?
    @State private var isOnline = true

    init(groupID: String) {
        self.groupID = groupID
        _transactions = State(initialValue: SquabbleTransactions(groupID: groupID))
    }

    var body: some View {
        Group {
            if let group = groups.group(id: groupID) {
                content(group)
            } else if groups.hasLoaded {
                SquabbleUnavailableView()
            }
        }
        .foregroundStyle(.white)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: groupID) { await transactions.observe() }
        .task {
            for await isOnline in connectivity.updates() {
                self.isOnline = isOnline
            }
        }
    }

    private var me: String? {
        session.user?.id
    }

    private func content(_ group: SquabbleGroup) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 20) {
                    header(group)
                    tiles(group)
                }
                totals(group)
                transactionsSection(group)
                membersSection(group)
                settingsSection(group)
                endSection(group)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        // The name moves up into the bar once the big one has scrolled under it.
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 140
        } action: { _, isPast in
            withAnimation(.easeInOut(duration: 0.2)) { isTitleInBar = isPast }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(verbatim: group.name)
                    .font(.headline)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .opacity(isTitleInBar ? 1 : 0)
            }
        }
        .squabbleToast($toast)
        .sheet(isPresented: $isAddingPeople) {
            AddPeopleSheet(groupID: group.id)
        }
        .sheet(isPresented: $isEditing) {
            SquabbleEditView(group: group)
                .presentationBackground(Color.backdropDeep)
                .tint(.white)
        }
        .sheet(isPresented: $isPickingCurrency) {
            SquabbleCurrencyChangeSheet(
                group: group,
                allowed: currencies(for: group),
                hasPayments: hasPayments(in: group)
            ) { code in
                Task { await changeCurrency(of: group, to: code) }
            }
        }
        .sheet(isPresented: $isSettlingUp) {
            if let me {
                SettleUpSheet(
                    group: group,
                    uid: me,
                    preselected: settleUpCreditor,
                    onRemind: { debtor, amount in remind(debtor, of: amount) }
                ) { from, to, amount in
                    record(from: from, to: to, amount: amount, in: group, by: me)
                }
                .presentationBackground(Color.backdropDeep)
            }
        }
        .overlay {
            if isShowingSettledStamp {
                SettledStamp { isShowingSettledStamp = false }
            }
        }
        .sheet(isPresented: $isReporting) {
            ChatReportSheet(subject: .squabble) { report in
                perform { try groups.report(group, report) }
                toast = .reported
            }
        }
        .transactionDetails($openTransaction, in: transactions, group: group, uid: me)
        .alert(
            Text(failure?.title ?? Failure.genericTitle),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure?.message ?? "")
        }
    }

    // MARK: - Header and tiles

    private func header(_ group: SquabbleGroup) -> some View {
        VStack(spacing: 4) {
            SquabbleImageView(group.image, size: 88)
                .padding(.bottom, 8)
            Text(verbatim: group.name)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            if group.isArchived {
                Label {
                    Text("Archived", comment: "Squabble info: label under the name of an archived squabble.")
                } icon: {
                    Image(systemName: "archivebox.fill")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
            } else {
                SquabbleInviteLink(group: group)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func tiles(_ group: SquabbleGroup) -> some View {
        HStack(spacing: 10) {
            SquabbleInfoTile(
                title: Text("Add", comment: "Squabble info: tile that opens the sheet to add people, by People list, handle or invite link."),
                systemImage: "person.badge.plus"
            ) {
                isAddingPeople = true
            }
            SquabbleInfoTile(
                title: Text("Edit", comment: "Squabble info: tile that opens the sheet to rename the squabble or change its picture."),
                systemImage: "pencil"
            ) {
                isEditing = true
            }
            // The flag and code say what it is; the label says what tapping does.
            SquabbleInfoTile(title: Text(verbatim: group.currencyCode)) {
                guard isOnline else {
                    failure = Failure(message: CurrencyChangeError.needsInternet.localizedDescription)
                    return
                }
                isPickingCurrency = true
            } icon: {
                if isChangingCurrency {
                    ProgressView()
                        .tint(.white)
                } else {
                    CurrencyFlag(option: CurrencyOption(code: group.currencyCode), size: 26)
                }
            }
            .disabled(isChangingCurrency)
            .accessibilityLabel(Text("Currency: \(group.currencyCode)", comment: "Squabble info, VoiceOver: the currency tile; the squabble's currency code."))
            .accessibilityHint(Text("Changes the squabble's currency", comment: "Squabble info, VoiceOver: hint on the currency tile."))
        }
        .disabled(group.isArchived)
    }

    /// Hidden for a squabble with bills the server hasn't recounted since totals were added,
    /// rather than showing zeros that aren't true.
    @ViewBuilder
    private func totals(_ group: SquabbleGroup) -> some View {
        if group.totals != nil || group.balances == nil {
            let spent = group.totals?.spentMinor ?? 0
            let mine = me.map { group.totals?.share(of: $0) ?? 0 } ?? 0
            VStack(spacing: 0) {
                totalRow(
                    Text("Total spent by the group", comment: "Squabble info: what all the squabble's bills add up to."),
                    systemImage: "person.3.fill",
                    Money(minorUnits: spent, currencyCode: group.currencyCode)
                )
                totalRow(
                    Text("Total spent by you", comment: "Squabble info: the user's own shares of the squabble's bills."),
                    systemImage: "person.fill",
                    Money(minorUnits: mine, currencyCode: group.currencyCode)
                )
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func totalRow(_ title: Text, systemImage: String, _ amount: Money) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                // The asset, not the tint: this page tints white.
                .foregroundStyle(Color.backdropTop)
                .frame(width: 32, height: 32)
                .background(Color.accent.opacity(0.25), in: .circle)
                .accessibilityHidden(true)
            title
                .font(.callout)
                .foregroundStyle(.white.opacity(0.8))
            Spacer(minLength: 12)
            Text(verbatim: amount.formatted())
                .font(.callout.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Transactions and members

    @ViewBuilder
    private func transactionsSection(_ group: SquabbleGroup) -> some View {
        let items = transactions.latest
        if !items.isEmpty {
            section(Text("Transactions", comment: "Squabble info: header above the latest bills and payments.")) {
                ForEach(items) { item in
                    Button {
                        openTransaction = item
                    } label: {
                        SquabbleTransactionRow(item: item, group: group, me: me)
                    }
                    .buttonStyle(.plain)
                }
                if transactions.hasMoreThanShown {
                    NavigationLink(value: HomeRoute.squabbleTransactions(id: group.id)) {
                        seeAllLabel
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func membersSection(_ group: SquabbleGroup) -> some View {
        let plan = SettleUpPlan(balances: group.balances ?? [:])
        let members = group.currentMembers
        let isCut = !showsAllMembers && members.count > Self.membersShown
        return section(Text("Members · \(members.count)", comment: "Squabble page: header above the members, with how many there are.")) {
            ForEach(isCut ? Array(members.prefix(Self.membersShown)) : members) { member in
                SquabbleMemberRow(
                    member: member,
                    group: group,
                    me: me,
                    plan: plan,
                    isExpanded: Binding(
                        get: { expandedMemberIDs.contains(member.id) },
                        set: { isExpanded in
                            if isExpanded { expandedMemberIDs.insert(member.id) } else { expandedMemberIDs.remove(member.id) }
                        }
                    )
                ) { debtor, amount in
                    remind(debtor, of: amount)
                } onSettleUp: { creditor in
                    settleUpCreditor = creditor
                    isSettlingUp = true
                }
                .transition(.reveal)
            }
            if isCut {
                seeAllButton {
                    withAnimation(.snappy) { showsAllMembers = true }
                }
            } else {
                ForEach(group.invitedPeople) { person in
                    invitedRow(person)
                }
            }
        }
    }

    /// Someone with an open invitation: shown, dimmed, until they accept or decline.
    private func invitedRow(_ person: InvitedPerson) -> some View {
        HStack(spacing: 14) {
            AvatarView(person.avatar, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: person.displayName)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Text("Invited, thinking about it", comment: "Squabble info: under someone with an open invitation to the squabble.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 0)
            Image(systemName: "envelope")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        // Quieter than the members: not in yet.
        .opacity(0.5)
    }

    /// The rest open in place: it's one card, not a page of its own.
    private static let membersShown = 5

    // MARK: - Settings

    private func settingsSection(_ group: SquabbleGroup) -> some View {
        let isPinned = preferences.isPinned(group.id)
        return section(Text("Settings", comment: "Squabble info: header above pinning, the link reset and reporting.")) {
            if !group.isArchived {
                settingsRow(
                    isPinned
                        ? Text("Unpin from favourites", comment: "Squabble info: takes the squabble out of the pinned ones at the top of the list.")
                        : Text("Pin to favourites", comment: "Squabble info: keeps the squabble at the top of the full list."),
                    systemImage: isPinned ? "pin.slash" : "pin"
                ) {
                    togglePin(group, isPinned: isPinned)
                }
                if group.createdBy == me {
                    settingsRow(
                        Text("Reset invite link", comment: "Squabble info: creator only; makes a new invite link and kills the old one."),
                        systemImage: "link.badge.plus"
                    ) {
                        confirming = .resetLink
                    }
                    .modifier(prompt(for: { $0 == .resetLink }, in: group))
                }
            }
            settingsRow(
                Text("Report an issue", comment: "Squabble info: opens the sheet to report the squabble's name or picture."),
                systemImage: "flag"
            ) {
                isReporting = true
            }
        }
    }

    private func endSection(_ group: SquabbleGroup) -> some View {
        let isCreator = group.createdBy == me
        return VStack(spacing: 0) {
            if !group.isArchived {
                endRow(Text("Leave squabble", comment: "Squabble info: leaves the squabble."), systemImage: "rectangle.portrait.and.arrow.right") {
                    startLeaving(group)
                }
                .modifier(prompt(for: { $0 == .leave }, in: group))
            }
            if isCreator {
                if group.isArchived {
                    endRow(Text("Reopen squabble", comment: "Squabble info: creator only; un-archives the squabble."), systemImage: "tray.and.arrow.up", isDestructive: false) {
                        perform { try groups.setArchived(false, group) }
                        toast = SquabbleToast(
                            title: LocalizedStringResource("Back in business", comment: "Toast after reopening an archived squabble."),
                            systemImage: "tray.and.arrow.up.fill"
                        )
                    }
                } else {
                    endRow(Text("Archive squabble", comment: "Squabble info: creator only; makes the squabble read-only."), systemImage: "archivebox") {
                        confirming = .archive
                    }
                    .modifier(prompt(for: { $0 == .archive }, in: group))
                }
                endRow(Text("Delete squabble", comment: "Squabble info: creator only; deletes the squabble for everyone."), systemImage: "trash") {
                    confirming = .delete
                }
                .modifier(prompt(for: { $0 == .delete }, in: group))
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private var seeAllLabel: some View {
        Text("See all", comment: "Home: button at the bottom of a tile that opens the full list.")
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
    }

    private func seeAllButton(action: @escaping () -> Void) -> some View {
        Button(action: action) { seeAllLabel }
            .buttonStyle(.plain)
    }

    private func section(_ title: Text, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SquabbleSectionHeader(title)
            VStack(spacing: 0) {
                rows()
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func settingsRow(_ title: Text, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.callout.weight(.medium))
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.1), in: .circle)
                title
                    .font(.callout)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Like a settings row, in red: the icon on a faint red disc.
    private func endRow(_ title: Text, systemImage: String, isDestructive: Bool = true, action: @escaping () -> Void) -> some View {
        let color = isDestructive ? Color.red : .white
        return Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.callout.weight(.medium))
                    .frame(width: 40, height: 40)
                    .background(color.opacity(isDestructive ? 0.16 : 0.1), in: .circle)
                title
                    .font(.callout)
                Spacer(minLength: 8)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private enum Confirmation: Identifiable, Equatable {
        case leave
        case archive
        case delete
        case resetLink

        var id: String {
            switch self {
            case .leave: "leave"
            case .archive: "archive"
            case .delete: "delete"
            case .resetLink: "resetLink"
            }
        }
    }

    private func currencies(for group: SquabbleGroup) -> Set<String> {
        (rates.rates?.currencyCodes ?? []).union([group.currencyCode])
    }

    private func togglePin(_ group: SquabbleGroup, isPinned: Bool) {
        perform {
            try preferences.setPinned(!isPinned, groupID: group.id, keeping: Set(groups.groups.map(\.id)))
        }
        toast = isPinned
            ? SquabbleToast(title: LocalizedStringResource("Unpinned", comment: "Toast after unpinning a squabble."), systemImage: "pin.slash.fill")
            : SquabbleToast(title: LocalizedStringResource("Pinned to the top", comment: "Toast after pinning a squabble."), systemImage: "pin.fill")
    }

    /// Leaving with money still open isn't allowed: it says to settle up first instead.
    private func startLeaving(_ group: SquabbleGroup) {
        guard let me else { return }
        if group.balance(of: me).minorUnits != 0 {
            failure = Failure(title: Failure.notSoFastTitle, message: GroupError.unsettled.localizedDescription)
            return
        }
        confirming = .leave
    }

    private func hasPayments(in group: SquabbleGroup) -> Bool {
        transactions.settlements.contains { !$0.isDeleted && !group.isClosed(chapter: $0.chapter) }
    }

    private func act(on confirmation: Confirmation, in group: SquabbleGroup) {
        switch confirmation {
        case .leave:
            perform { try groups.leave(group) }
            closeSquabble(group.id)
        case .archive:
            perform { try groups.setArchived(true, group) }
            toast = SquabbleToast(
                title: LocalizedStringResource("Archived. Case closed.", comment: "Toast after archiving a squabble."),
                systemImage: "archivebox.fill"
            )
        case .delete:
            perform { try groups.delete(group) }
            closeSquabble(group.id)
        case .resetLink:
            Task { await resetLink(of: group) }
        }
    }

    private func resetLink(of group: SquabbleGroup) async {
        do {
            _ = try await invites.resetInvite(for: group.id)
            toast = SquabbleToast(
                title: LocalizedStringResource("New link, who dis?", comment: "Toast after resetting a squabble's invite link; the old one no longer works."),
                systemImage: "link"
            )
        } catch {
            failure = Failure(message: error.localizedDescription)
        }
    }

    private func changeCurrency(of group: SquabbleGroup, to code: String) async {
        isChangingCurrency = true
        defer { isChangingCurrency = false }
        do {
            try await currencyService.changeCurrency(of: group.id, to: code)
            toast = SquabbleToast(
                title: LocalizedStringResource("Now squabbling in \(code)", comment: "Toast after changing a squabble's currency; its code."),
                systemImage: "dollarsign.arrow.circlepath"
            )
        } catch {
            failure = Failure(message: error.localizedDescription)
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            AppLog.error(error, "Squabble settings action failed")
            failure = Failure(message: error.localizedDescription)
        }
    }

    /// Stamps "SETTLED" when this payment brings the user to zero, as in the chat.
    private func record(from: String, to: String, amount: Money, in group: SquabbleGroup, by uid: String) {
        let before = group.balance(of: uid).minorUnits
        let after = before + (from == uid ? amount.minorUnits : 0) - (to == uid ? amount.minorUnits : 0)
        transactions.recordSettlement(from: from, to: to, amount: amount, by: uid)
        if before != 0, after == 0 { isShowingSettledStamp = true }
    }

    private func remind(_ debtor: String, of amount: Money) {
        guard let me else { return }
        Task { await transactions.remind(debtor, of: amount, by: me) }
        toast = SquabbleToast(
            title: LocalizedStringResource("Nudge sent", comment: "Toast after reminding someone who owes the user from a squabble's info page."),
            systemImage: "bell.fill"
        )
    }

    // MARK: - Prompts

    private func prompt(for matches: @escaping (Confirmation) -> Bool, in group: SquabbleGroup) -> ConfirmationAnchor {
        ConfirmationAnchor(
            matches: matches,
            confirming: $confirming,
            title: { title(of: $0, in: group) },
            buttonLabel: { buttonLabel(of: $0, in: group) },
            message: { message(of: $0, in: group) },
            act: { act(on: $0, in: group) }
        )
    }

    /// Each prompt hangs off the row that asked for it: on iOS 26 and later a confirmation
    /// dialog is a popover pointing at the view it's attached to.
    private struct ConfirmationAnchor: ViewModifier {
        let matches: (Confirmation) -> Bool
        @Binding var confirming: Confirmation?
        let title: (Confirmation) -> Text
        let buttonLabel: (Confirmation) -> Text
        let message: (Confirmation) -> String
        let act: (Confirmation) -> Void

        func body(content: Content) -> some View {
            let shown = confirming.flatMap { matches($0) ? $0 : nil }
            content.confirmationDialog(
                shown.map(title) ?? Text(verbatim: ""),
                isPresented: Binding(get: { shown != nil }, set: { if !$0 { confirming = nil } }),
                titleVisibility: .visible,
                presenting: shown
            ) { confirmation in
                Button(role: .destructive) {
                    act(confirmation)
                } label: {
                    buttonLabel(confirmation)
                }
                Button(role: .cancel) {} label: {
                    Text("Never mind", comment: "Squabble settings: cancel button in a confirmation prompt.")
                }
            } message: { confirmation in
                Text(verbatim: message(confirmation))
            }
        }
    }

    private func title(of confirmation: Confirmation, in group: SquabbleGroup) -> Text {
        switch confirmation {
        case .leave:
            group.memberIds == [me]
                ? Text("Leave and delete “\(group.name)”?", comment: "Leave prompt when the user is the last member; the squabble's name.")
                : Text("Leave “\(group.name)”?", comment: "Leave prompt: title; the squabble's name.")
        case .archive:
            Text("Archive “\(group.name)”?", comment: "Archive prompt: title; the squabble's name.")
        case .delete:
            Text("Delete “\(group.name)” for everyone?", comment: "Delete prompt: title; the squabble's name.")
        case .resetLink:
            Text("Reset the invite link?", comment: "Reset link prompt: title.")
        }
    }

    private func buttonLabel(of confirmation: Confirmation, in group: SquabbleGroup) -> Text {
        switch confirmation {
        case .leave:
            Text("Leave", comment: "Leave prompt: the button that leaves.")
        case .archive:
            Text("Archive", comment: "Archive prompt: the button that archives.")
        case .delete:
            Text("Delete for everyone", comment: "Delete prompt: the button that deletes the squabble.")
        case .resetLink:
            Text("Reset link", comment: "Reset link prompt: the button that resets it.")
        }
    }

    private func message(of confirmation: Confirmation, in group: SquabbleGroup) -> String {
        switch confirmation {
        case .leave:
            if group.memberIds == [me] {
                return String(localized: "You're the last one here, so the squabble and everything in it goes with you.", comment: "Leave prompt when the user is the last member.")
            }
            let base = String(localized: "It disappears from your list. Its bills stay as they are.", comment: "Leave prompt: what leaving does.")
            if group.createdBy == me, let me, let successor = group.successor(to: me) {
                let name = BillText.name(of: successor, in: group)
                return base + "\n\n" + String(localized: "\(name) takes over running it.", comment: "Leave prompt, for the creator: who becomes the creator; their name.")
            }
            return base
        case .archive:
            return String(localized: "Nobody can add anything any more, but the balances still count. It moves to Archived squabbles on your account page, where you can reopen it.", comment: "Archive prompt: what archiving does.")
        case .delete:
            let base = String(localized: "Every bill, payment and message goes, for everyone. This can't be undone.", comment: "Delete prompt: what deleting does.")
            guard !group.isEveryoneSettled else { return base }
            let warning = String(localized: "Somebody still owes somebody, and that goes with it too.", comment: "Delete prompt: added when balances are still open.")
            return base + "\n\n" + warning
        case .resetLink:
            return String(localized: "The old link and QR code stop working. Anyone already in stays in.", comment: "Reset link prompt: what resetting does.")
        }
    }
}

private extension SquabbleInfoView {
    struct Failure {
        static let genericTitle = LocalizedStringResource("Something went wrong")
        static let notSoFastTitle = LocalizedStringResource(
            "Not so fast",
            comment: "Squabble settings: alert title when leaving or changing currency is blocked by unsettled money."
        )

        var title: LocalizedStringResource = genericTitle
        let message: String
    }
}
