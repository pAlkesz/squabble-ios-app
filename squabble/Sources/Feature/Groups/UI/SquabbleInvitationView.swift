import SwiftUI

/// An invitation opened from a list (docs/specs/groups.md, "Where invitations show"): only
/// what the invitation carries, since the invited person can't read the squabble, and Join or
/// Decline. Nothing else to do here until they answer.
struct SquabbleInvitationView: View {
    let groupID: String
    /// Joined: the squabble takes this page's place.
    let onJoined: (String) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @State private var isJoining = false
    /// Kept while joining: accepting deletes the invitation before the squabble takes the
    /// page's place, which left an empty page in between.
    @State private var joiningInvitation: SquabbleInvitation?
    @State private var failure: String?

    var body: some View {
        Group {
            if let invitation = invitation ?? joiningInvitation {
                content(invitation)
                    .safeAreaBar(edge: .bottom) { buttons(invitation) }
            } else {
                ContentUnavailableView {
                    Label {
                        Text("This invitation is gone", comment: "Invitation page: the invitation was withdrawn or answered elsewhere.")
                    } icon: {
                        Image(systemName: "envelope.open")
                    }
                } description: {
                    Text("They took it back, or you already answered it.", comment: "Invitation page: why the invitation is gone.")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            Text("Couldn't join", comment: "Home: title of the alert when accepting an invitation failed."),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure ?? "")
        }
    }

    private var invitation: SquabbleInvitation? {
        groups.invitations.first { $0.id == groupID }
    }

    private func content(_ invitation: SquabbleInvitation) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                SquabbleImageView(invitation.image, size: 120)
                VStack(spacing: 8) {
                    Text("You're invited to", comment: "Join sheet and invitation page: line above the squabble's name.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(verbatim: invitation.name)
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    if let count = invitation.memberCount {
                        Text("^[\(count) members](inflect: true) already squabbling", comment: "Join sheet: how many people are in the squabble.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                HStack(spacing: 10) {
                    if let avatar = invitation.invitedByAvatar {
                        AvatarView(avatar, size: 32)
                    }
                    Text(verbatim: SquabbleInvitationRow.invitedBy(invitation))
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.white.opacity(0.08), in: .capsule)
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private func buttons(_ invitation: SquabbleInvitation) -> some View {
        VStack(spacing: 10) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Join the squabble", comment: "Join sheet and invitation page: button that joins."),
                kind: .prominent,
                isLoading: isJoining
            ) {
                Task { await join(invitation) }
            }
            SquabbleGlassButton(
                title: LocalizedStringResource("Decline", comment: "Invitation page: turns the invitation down."),
                kind: .clear
            ) {
                decline(invitation)
            }
            .disabled(isJoining)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    private func join(_ invitation: SquabbleInvitation) async {
        isJoining = true
        joiningInvitation = invitation
        defer {
            isJoining = false
            joiningInvitation = nil
        }
        do {
            try await groups.accept(invitation)
            // The squabble arrives through the groups listener; opening it before would show
            // it as unavailable.
            for _ in 0..<50 where groups.group(id: invitation.id) == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
            onJoined(invitation.id)
        } catch {
            failure = error.localizedDescription
        }
    }

    private func decline(_ invitation: SquabbleInvitation) {
        do {
            try groups.decline(invitation)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
