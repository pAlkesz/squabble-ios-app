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
    @Environment(\.popToHome) private var popToHome
    @Injected(\.inviteRepository) private var invites
    @Injected(\.groupCurrencyService) private var currencyService
    @Injected(\.connectivityMonitor) private var connectivity
    @State private var transactions: SquabbleTransactions
    @State private var isTitleInBar = false
    @State private var expandedMemberID: String?
    @State private var isInviting = false
    @State private var isEditing = false
    @State private var isPickingCurrency = false
    @State private var pickedCurrency = ""
    @State private var isChangingCurrency = false
    @State private var isReporting = false
    @State private var openBillID: OpenItem?
    @State private var openSettlementID: OpenItem?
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
            VStack(alignment: .leading, spacing: 28) {
                header(group)
                VStack(spacing: 16) {
                    tiles(group)
                    totals(group)
                }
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
            geometry.contentOffset.y + geometry.contentInsets.top > 190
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
        .sheet(isPresented: $isInviting) {
            SquabbleInviteSheet(groupID: group.id)
        }
        .sheet(isPresented: $isEditing) {
            SquabbleEditView(group: group)
                .presentationBackground(Color.backdropDeep)
                .tint(.white)
        }
        .sheet(isPresented: $isPickingCurrency, onDismiss: { confirmCurrency(in: group) }) {
            NavigationStack {
                SquabbleCurrencyPicker(selection: $pickedCurrency, allowed: currencies(for: group))
                    .background { Color.backdropDeep.ignoresSafeArea() }
            }
            .presentationBackground(Color.backdropDeep)
            .tint(.white)
        }
        .sheet(isPresented: $isReporting) {
            ChatReportSheet(subject: .squabble) { reason in
                perform { try groups.report(group, reason: reason) }
                toast = .reported
            }
        }
        .sheet(item: $openBillID) { open in
            if let uid = me, let bill = transactions.bill(id: open.id), !bill.isDeleted {
                BillDetailView(
                    bill: bill,
                    group: group,
                    uid: uid,
                    onSave: { transactions.save($0) },
                    onDelete: { transactions.delete(bill, by: uid) }
                )
                .presentationBackground(Color.backdropDeep)
            }
        }
        .sheet(item: $openSettlementID) { open in
            if let uid = me, let settlement = transactions.settlement(id: open.id), !settlement.isDeleted {
                SettlementDetailView(settlement: settlement, group: group, uid: uid) {
                    transactions.delete(settlement, by: uid)
                }
                .presentationBackground(Color.backdropDeep)
            }
        }
        .confirmationDialog(
            confirming.map { title(of: $0, in: group) } ?? Text(verbatim: ""),
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { confirmation in
            Button(role: confirmation.isDestructive ? .destructive : nil) {
                act(on: confirmation, in: group)
            } label: {
                buttonLabel(of: confirmation, in: group)
            }
            Button(role: .cancel) {} label: {
                Text("Never mind", comment: "Squabble settings: cancel button in a confirmation prompt.")
            }
        } message: { confirmation in
            Text(verbatim: message(of: confirmation, in: group))
        }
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
        VStack(spacing: 10) {
            SquabbleImageView(group.image, size: 120)
            Text(verbatim: group.name)
                .font(.largeTitle.bold())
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
        .padding(.top, 8)
    }

    private func tiles(_ group: SquabbleGroup) -> some View {
        HStack(spacing: 10) {
            SquabbleInfoTile(
                title: Text("Invite", comment: "Squabble info: tile that opens the invite sheet."),
                systemImage: "square.and.arrow.up"
            ) {
                isInviting = true
            }
            SquabbleInfoTile(
                title: Text("Edit", comment: "Squabble info: tile that opens the sheet to rename the squabble or change its picture."),
                systemImage: "pencil"
            ) {
                isEditing = true
            }
            SquabbleInfoTile(
                title: Text("Currency", comment: "Squabble info: tile that changes the squabble's currency; its code shows under it."),
                systemImage: isChangingCurrency ? "hourglass" : "dollarsign.arrow.circlepath",
                detail: Text(verbatim: group.currencyCode)
            ) {
                guard isOnline else {
                    failure = Failure(message: CurrencyChangeError.needsInternet.localizedDescription)
                    return
                }
                pickedCurrency = group.currencyCode
                isPickingCurrency = true
            }
            .disabled(isChangingCurrency)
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
                    Money(minorUnits: spent, currencyCode: group.currencyCode)
                )
                totalRow(
                    Text("Total spent by you", comment: "Squabble info: the user's own shares of the squabble's bills."),
                    Money(minorUnits: mine, currencyCode: group.currencyCode)
                )
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func totalRow(_ title: Text, _ amount: Money) -> some View {
        HStack {
            title
                .foregroundStyle(.white.opacity(0.75))
            Spacer(minLength: 12)
            Text(verbatim: amount.formatted())
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }

    // MARK: - Transactions and members

    @ViewBuilder
    private func transactionsSection(_ group: SquabbleGroup) -> some View {
        let items = transactions.latest
        if !items.isEmpty {
            section(Text("Transactions", comment: "Squabble info: header above the latest bills and payments.")) {
                ForEach(items) { item in
                    Button {
                        switch item {
                        case .bill(let bill): openBillID = OpenItem(id: bill.id)
                        case .settlement(let settlement): openSettlementID = OpenItem(id: settlement.id)
                        }
                    } label: {
                        SquabbleTransactionRow(item: item, group: group, me: me)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func membersSection(_ group: SquabbleGroup) -> some View {
        let plan = SettleUpPlan(balances: group.balances ?? [:])
        return section(Text("Members · \(group.currentMembers.count)", comment: "Squabble page: header above the members, with how many there are.")) {
            ForEach(group.currentMembers) { member in
                SquabbleMemberRow(
                    member: member,
                    group: group,
                    me: me,
                    plan: plan,
                    isExpanded: Binding(
                        get: { expandedMemberID == member.id },
                        set: { expandedMemberID = $0 ? member.id : nil }
                    )
                )
            }
        }
    }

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
                }
            }
            settingsRow(
                Text("Report an issue", comment: "Squabble info: opens the sheet to report the squabble's name or picture."),
                systemImage: "flag",
                hasChevron: true
            ) {
                isReporting = true
            }
        }
    }

    private func endSection(_ group: SquabbleGroup) -> some View {
        let isCreator = group.createdBy == me
        return VStack(spacing: 0) {
            if !group.isArchived {
                endRow(Text("Leave squabble", comment: "Squabble info: leaves the squabble.")) {
                    startLeaving(group)
                }
            }
            if isCreator {
                if group.isArchived {
                    endRow(Text("Reopen squabble", comment: "Squabble info: creator only; un-archives the squabble."), isDestructive: false) {
                        perform { try groups.setArchived(false, group) }
                        toast = SquabbleToast(
                            title: LocalizedStringResource("Back in business", comment: "Toast after reopening an archived squabble."),
                            systemImage: "tray.and.arrow.up.fill"
                        )
                    }
                } else {
                    endRow(Text("Archive squabble", comment: "Squabble info: creator only; makes the squabble read-only.")) {
                        confirming = .archive
                    }
                }
                endRow(Text("Delete squabble", comment: "Squabble info: creator only; deletes the squabble for everyone.")) {
                    confirming = .delete
                }
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private func section(_ title: Text, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                rows()
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func settingsRow(_ title: Text, systemImage: String, hasChevron: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.1), in: .circle)
                title
                Spacer(minLength: 8)
                if hasChevron {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func endRow(_ title: Text, isDestructive: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .foregroundStyle(isDestructive ? Color.red : .white)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.horizontal, 16)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private struct OpenItem: Identifiable {
        let id: String
    }

    private enum Confirmation: Identifiable {
        case leave
        case archive
        case delete
        case resetLink
        case changeCurrency(String)

        var id: String {
            switch self {
            case .leave: "leave"
            case .archive: "archive"
            case .delete: "delete"
            case .resetLink: "resetLink"
            case .changeCurrency(let code): "currency-\(code)"
            }
        }

        var isDestructive: Bool {
            switch self {
            case .leave, .archive, .delete, .resetLink: true
            case .changeCurrency: false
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

    /// Leaving with money still open isn't allowed: it says what's left to settle instead.
    private func startLeaving(_ group: SquabbleGroup) {
        guard let me else { return }
        if group.balance(of: me).minorUnits != 0 {
            let lines = debtLines(in: group, involving: me)
            failure = Failure(
                title: Failure.notSoFastTitle,
                message: ([GroupError.unsettled.localizedDescription] + lines).joined(separator: "\n\n")
            )
            return
        }
        confirming = .leave
    }

    /// Asked once the currency list has gone, so the prompt doesn't fight the sheet.
    private func confirmCurrency(in group: SquabbleGroup) {
        let code = pickedCurrency
        guard !code.isEmpty, code != group.currencyCode else { return }
        if hasPayments(in: group), !group.isEveryoneSettled {
            failure = Failure(title: Failure.notSoFastTitle, message: CurrencyChangeError.unsettled.localizedDescription)
            return
        }
        confirming = .changeCurrency(code)
    }

    private func hasPayments(in group: SquabbleGroup) -> Bool {
        transactions.settlements.contains { !$0.isDeleted && !group.isClosed(chapter: $0.chapter) }
    }

    private func act(on confirmation: Confirmation, in group: SquabbleGroup) {
        switch confirmation {
        case .leave:
            perform { try groups.leave(group) }
            popToHome()
        case .archive:
            perform { try groups.setArchived(true, group) }
            toast = SquabbleToast(
                title: LocalizedStringResource("Archived. Case closed.", comment: "Toast after archiving a squabble."),
                systemImage: "archivebox.fill"
            )
        case .delete:
            perform { try groups.delete(group) }
            popToHome()
        case .resetLink:
            Task { await resetLink(of: group) }
        case .changeCurrency(let code):
            Task { await changeCurrency(of: group, to: code) }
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

    // MARK: - Prompts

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
        case .changeCurrency(let code):
            Text("Switch to \(code)?", comment: "Currency change prompt: title; the new currency's code.")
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
        case .changeCurrency(let code):
            Text("Switch to \(code)", comment: "Currency change prompt: the button that changes it; the new currency's code.")
        }
    }

    private func message(of confirmation: Confirmation, in group: SquabbleGroup) -> String {
        let debts = debtLines(in: group, involving: nil)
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
            let base = String(localized: "Nobody can add anything any more, but the balances still count. You can reopen it later.", comment: "Archive prompt: what archiving does.")
            return debts.isEmpty ? base : base + "\n\n" + debts.joined(separator: "\n")
        case .delete:
            let base = String(localized: "Every bill, payment and message goes, for everyone. This can't be undone.", comment: "Delete prompt: what deleting does.")
            guard !debts.isEmpty else { return base }
            let warning = String(localized: "These debts go with it:", comment: "Delete prompt: before the list of who still owes whom.")
            return base + "\n\n" + warning + "\n" + debts.joined(separator: "\n")
        case .resetLink:
            return String(localized: "The old link and QR code stop working. Anyone already in stays in.", comment: "Reset link prompt: what resetting does.")
        case .changeCurrency(let code):
            if hasPayments(in: group) {
                return String(
                    localized: "Everyone's settled, so the books close: bills and payments so far stay in \(group.currencyCode) as history, and the squabble starts again at zero in \(code).",
                    comment: "Currency change prompt when there are payments: the old currency's code, then the new one's."
                )
            }
            return String(localized: "Every bill is converted again at the rate of its own day. Switching back gives the same numbers.", comment: "Currency change prompt when there are no payments.")
        }
    }

    /// "Anna owes Béla 12 €", from the fewest-payments plan; only those involving `uid` if given.
    private func debtLines(in group: SquabbleGroup, involving uid: String?) -> [String] {
        SettleUpPlan(balances: group.balances ?? [:]).transfers
            .filter { uid == nil || $0.from == uid || $0.to == uid }
            .map { transfer in
                let amount = Money(minorUnits: transfer.amountMinor, currencyCode: group.currencyCode).formatted()
                if transfer.from == me {
                    return String(localized: "You owe \(BillText.name(of: transfer.to, in: group)) \(amount)", comment: "Squabble settings prompt: a debt of the user's; who to, then the amount.")
                }
                let debtor = BillText.name(of: transfer.from, in: group)
                if transfer.to == me {
                    return String(localized: "\(debtor) owes you \(amount)", comment: "Squabble settings prompt: someone owes the user; their name, then the amount.")
                }
                return String(
                    localized: "\(debtor) owes \(BillText.name(of: transfer.to, in: group)) \(amount)",
                    comment: "Squabble settings prompt: one member owes another; the debtor's name, the creditor's, then the amount."
                )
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
