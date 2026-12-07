import FactoryKit
import SwiftUI

/// Every member, pushed from Manage on the info page, like Revolut's: the user can leave, the
/// creator can remove anyone who's settled, and + adds people (docs/specs/groups.md,
/// "Members page"). Open invitations follow, dimmed.
struct SquabbleMembersView: View {
    let groupID: String

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(\.closeSquabble) private var closeSquabble
    @Injected(\.memberRemovalService) private var removal
    @State private var isAddingPeople = false
    @State private var confirming: Confirmation?
    @State private var removing: Set<String> = []
    @State private var failure: Failure?
    @State private var toast: SquabbleToast?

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
                                invitedRow(person)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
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
                    .accessibilityLabel(Text("Add people", comment: "Add people sheet: title."))
                }
            }
        }
        .sheet(isPresented: $isAddingPeople) {
            AddPeopleSheet(groupID: group.id)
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
            if removing.contains(member.id) {
                ProgressView()
                    .tint(.white)
                    .frame(width: 44, height: 44)
            } else {
                actionButton(systemImage: "trash") {
                    startRemoving(member, from: group)
                }
                .accessibilityLabel(Text("Remove \(BillText.name(of: member.id, in: group))", comment: "Members page, VoiceOver: the button that removes a member; their name."))
                .modifier(prompt(for: .remove(member.id), in: group))
            }
        }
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

    // MARK: - Actions

    private enum Confirmation: Equatable {
        case leave
        case remove(String)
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
            failure = Failure(title: Failure.notSoFastTitle, message: MemberRemovalError.unsettled.localizedDescription)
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
        }
    }

    private func remove(_ uid: String, from group: SquabbleGroup) async {
        removing.insert(uid)
        defer { removing.remove(uid) }
        do {
            try await removal.remove(uid, from: group.id)
            toast = SquabbleToast(
                title: LocalizedStringResource("Shown the door", comment: "Toast after removing someone from a squabble."),
                systemImage: "door.left.hand.open"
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
        }
    }

    private func buttonLabel(of confirmation: Confirmation) -> Text {
        switch confirmation {
        case .leave:
            SquabbleLeavePrompt.buttonLabel
        case .remove:
            Text("Remove", comment: "Remove member prompt: the button that removes them.")
        }
    }

    private func message(of confirmation: Confirmation, in group: SquabbleGroup) -> String {
        switch confirmation {
        case .leave:
            SquabbleLeavePrompt.message(group, me: me)
        case .remove:
            String(localized: "The squabble disappears from their list. Their bills stay as they are, and you can add them back later.", comment: "Remove member prompt: what removing does.")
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
