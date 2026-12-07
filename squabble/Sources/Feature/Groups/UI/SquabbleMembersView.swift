import FactoryKit
import SwiftUI

/// Every member, pushed from Manage on the info page, like Revolut's: the user can leave, the
/// creator can remove anyone who's settled, and + adds people (docs/specs/groups.md,
/// "Members page"). Open invitations follow, dimmed, which the inviter or the creator can
/// withdraw.
struct SquabbleMembersView: View {
    let groupID: String

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(\.closeSquabble) private var closeSquabble
    @Injected(\.membershipService) private var membership
    @State private var isAddingPeople = false
    @State private var confirming: Confirmation?
    /// People being removed or uninvited, while the server answers.
    @State private var busy: Set<String> = []
    @State private var failure: Failure?
    @State private var toast: SquabbleToast?
    @Namespace private var transitions

    var body: some View {
        Group {
            if let group = groups.group(id: groupID) {
                content(group)
            } else if groups.hasLoaded {
                SquabbleUnavailableView()
            }
        }
        .foregroundStyle(.white)
        .navigationTitle(Text("Members", comment: "Members page: title."))
        .navigationBarTitleDisplayMode(.large)
    }

    private var me: String? {
        session.user?.id
    }

    private func content(_ group: SquabbleGroup) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                card {
                    ForEach(group.currentMembers) { member in
                        memberRow(member, in: group)
                    }
                }
                if !group.invitedPeople.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SquabbleSectionHeader(Text("Invited", comment: "Members page: header above the people with an open invitation."))
                        card {
                            ForEach(group.invitedPeople) { person in
                                invitedRow(person, in: group)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .toolbar {
            if !group.isArchived {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isAddingPeople = true
                    } label: {
                        Image(systemName: "plus")
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel(Text("Add members", comment: "Add members sheet: title, and the members page's + button for VoiceOver."))
                }
                .matchedTransitionSource(id: Self.addSource, in: transitions)
            }
        }
        .sheet(isPresented: $isAddingPeople) {
            AddMembersSheet(groupID: group.id)
                .navigationTransition(.zoom(sourceID: Self.addSource, in: transitions))
        }
        .squabbleToast($toast)
        .alert(
            Text(failure?.title ?? Failure.genericTitle),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure?.message ?? "")
        }
    }

    private func card(@ViewBuilder rows: () -> some View) -> some View {
        VStack(spacing: 0) {
            rows()
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    // MARK: - Rows

    private func memberRow(_ member: GroupMember, in group: SquabbleGroup) -> some View {
        HStack(spacing: 14) {
            AvatarView(member.avatar, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: BillText.name(of: member.id, in: group, me: me))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if member.id == group.createdBy {
                        Text("Started it", comment: "Squabble page: tag on the row of whoever created (and runs) the squabble.")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.14), in: .capsule)
                    }
                }
                if let handle = member.handle {
                    Text(verbatim: handle.description)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing(for: member, in: group)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func trailing(for member: GroupMember, in group: SquabbleGroup) -> some View {
        if group.isArchived {
            EmptyView()
        } else if member.id == me {
            actionButton(systemImage: "rectangle.portrait.and.arrow.right") {
                startLeaving(group)
            }
            .accessibilityLabel(Text("Leave squabble", comment: "Squabble info: leaves the squabble."))
            .modifier(prompt(for: .leave, in: group))
        } else if group.createdBy == me {
            if busy.contains(member.id) {
                spinner
            } else {
                actionButton(systemImage: "trash") {
                    startRemoving(member, from: group)
                }
                .accessibilityLabel(Text("Remove \(BillText.name(of: member.id, in: group))", comment: "Members page, VoiceOver: the button that removes a member; their name."))
                .modifier(prompt(for: .remove(member.id), in: group))
            }
        }
    }

    private static let addSource = "addMembers"

    private var spinner: some View {
        ProgressView()
            .tint(.white)
            .frame(width: 44, height: 44)
    }

    private func actionButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Someone with an open invitation: shown, dimmed, until they accept or decline. Whoever
    /// sent it, or the creator, can take it back.
    private func invitedRow(_ person: InvitedPerson, in group: SquabbleGroup) -> some View {
        HStack(spacing: 14) {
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
            }
            // Quieter than the members: not in yet. The button stays as bright as theirs.
            .opacity(0.5)
            Spacer(minLength: 8)
            if !group.isArchived, person.invitedBy == me || group.createdBy == me {
                if busy.contains(person.id) {
                    spinner
                } else {
                    actionButton(systemImage: "xmark") {
                        confirming = .withdraw(person.id)
                    }
                    .accessibilityLabel(Text("Withdraw the invitation for \(person.displayName)", comment: "Members page, VoiceOver: the button that takes back an open invitation; the invited person's name."))
                    .modifier(prompt(for: .withdraw(person.id), in: group))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Actions

    private enum Confirmation: Equatable {
        case leave
        case remove(String)
        case withdraw(String)
    }

    /// Leaving with money still open isn't allowed: it says to settle up first instead.
    private func startLeaving(_ group: SquabbleGroup) {
        guard let me else { return }
        guard group.balance(of: me).minorUnits == 0 else {
            failure = Failure(title: Failure.notSoFastTitle, message: GroupError.unsettled.localizedDescription)
            return
        }
        confirming = .leave
    }

    /// The server checks again; this saves asking it when the answer is already known.
    private func startRemoving(_ member: GroupMember, from group: SquabbleGroup) {
        guard group.balance(of: member.id).minorUnits == 0 else {
            failure = Failure(title: Failure.notSoFastTitle, message: MembershipError.unsettled.localizedDescription)
            return
        }
        confirming = .remove(member.id)
    }

    private func act(on confirmation: Confirmation, in group: SquabbleGroup) {
        switch confirmation {
        case .leave:
            do {
                try groups.leave(group)
                closeSquabble(group.id)
            } catch {
                AppLog.error(error, "Leaving a squabble failed")
                failure = Failure(message: error.localizedDescription)
            }
        case .remove(let uid):
            Task { await remove(uid, from: group) }
        case .withdraw(let uid):
            Task { await withdraw(uid, from: group) }
        }
    }

    private func remove(_ uid: String, from group: SquabbleGroup) async {
        busy.insert(uid)
        defer { busy.remove(uid) }
        do {
            try await membership.remove(uid, from: group.id)
            toast = SquabbleToast(
                title: LocalizedStringResource("Shown the door", comment: "Toast after removing someone from a squabble."),
                systemImage: "door.left.hand.open"
            )
        } catch {
            failure = Failure(message: error.localizedDescription)
        }
    }

    private func withdraw(_ uid: String, from group: SquabbleGroup) async {
        busy.insert(uid)
        defer { busy.remove(uid) }
        do {
            try await membership.withdrawInvitation(of: uid, to: group.id)
            toast = SquabbleToast(
                title: LocalizedStringResource("Invitation withdrawn", comment: "Toast after taking back an open invitation to a squabble."),
                systemImage: "envelope.open.fill"
            )
        } catch {
            failure = Failure(message: error.localizedDescription)
        }
    }

    // MARK: - Prompts

    private func prompt(for confirmation: Confirmation, in group: SquabbleGroup) -> ConfirmationAnchor {
        ConfirmationAnchor(
            confirmation: confirmation,
            confirming: $confirming,
            title: title(of: confirmation, in: group),
            buttonLabel: buttonLabel(of: confirmation),
            message: message(of: confirmation, in: group)
        ) {
            act(on: confirmation, in: group)
        }
    }

    /// Each prompt hangs off the button that asked for it: on iOS 26 and later a confirmation
    /// dialog is a popover pointing at the view it's attached to.
    private struct ConfirmationAnchor: ViewModifier {
        let confirmation: Confirmation
        @Binding var confirming: Confirmation?
        let title: Text
        let buttonLabel: Text
        let message: String
        let act: () -> Void

        func body(content: Content) -> some View {
            content.confirmationDialog(
                title,
                isPresented: Binding(get: { confirming == confirmation }, set: { if !$0 { confirming = nil } }),
                titleVisibility: .visible
            ) {
                Button(role: .destructive, action: act) {
                    buttonLabel
                }
                Button(role: .cancel) {} label: {
                    Text("Never mind", comment: "Squabble settings: cancel button in a confirmation prompt.")
                }
            } message: {
                Text(verbatim: message)
            }
        }
    }

    private func title(of confirmation: Confirmation, in group: SquabbleGroup) -> Text {
        switch confirmation {
        case .leave:
            SquabbleLeavePrompt.title(group, me: me)
        case .remove(let uid):
            Text("Remove \(BillText.name(of: uid, in: group)) from “\(group.name)”?", comment: "Remove member prompt: title; the member's name, then the squabble's.")
        case .withdraw(let uid):
            Text("Withdraw the invitation for \(group.invited[uid]?.displayName ?? "")?", comment: "Withdraw invitation prompt: title; the invited person's name.")
        }
    }

    private func buttonLabel(of confirmation: Confirmation) -> Text {
        switch confirmation {
        case .leave:
            SquabbleLeavePrompt.buttonLabel
        case .remove:
            Text("Remove", comment: "Remove member prompt: the button that removes them.")
        case .withdraw:
            Text("Withdraw", comment: "Withdraw invitation prompt: the button that takes it back.")
        }
    }

    private func message(of confirmation: Confirmation, in group: SquabbleGroup) -> String {
        switch confirmation {
        case .leave:
            SquabbleLeavePrompt.message(group, me: me)
        case .remove:
            String(localized: "The squabble disappears from their list. Their bills stay as they are, and you can add them back later.", comment: "Remove member prompt: what removing does.")
        case .withdraw:
            String(localized: "It disappears from their home screen before they make up their mind. You can invite them again later.", comment: "Withdraw invitation prompt: what withdrawing does.")
        }
    }
}

private extension SquabbleMembersView {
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
