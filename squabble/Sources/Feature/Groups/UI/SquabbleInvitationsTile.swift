import SwiftUI

/// Home's tile of invitations from people the user hasn't squabbled with
/// (docs/specs/groups.md, "Adding people"): each squabble's picture and name, who invited them,
/// and Join or decline. Only shown while there are any.
struct SquabbleInvitationsTile: View {
    /// Opens the squabble once joined.
    let onJoined: (String) -> Void

    @Environment(GroupsStore.self) private var groups
    @State private var joining: String?
    @State private var failure: String?

    var body: some View {
        HomeTile(title: Text("Invitations", comment: "Home: title of the tile listing invitations to squabbles.")) {
            ForEach(groups.invitations) { invitation in
                row(invitation)
                    .transition(SquabbleRow.arrival)
            }
        }
        .animation(SquabbleRow.reorder, value: groups.invitations.map(\.id))
        .alert(
            Text("Couldn't join", comment: "Home: title of the alert when accepting an invitation failed."),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure ?? "")
        }
    }

    private func row(_ invitation: SquabbleInvitation) -> some View {
        HStack(spacing: 14) {
            SquabbleImageView(invitation.image, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: invitation.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text(verbatim: Self.invitedBy(invitation))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if joining == invitation.id {
                ProgressView().tint(.white)
            } else {
                Button {
                    Task { await join(invitation) }
                } label: {
                    Text("Join", comment: "Home: button that accepts an invitation to a squabble.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.backdropDeep)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(.white, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(joining != nil)
                Button {
                    decline(invitation)
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .frame(width: 32, height: 32)
                        .background(.white.opacity(0.14), in: .circle)
                }
                .buttonStyle(.plain)
                .disabled(joining != nil)
                .accessibilityLabel(Text("Decline", comment: "Home, VoiceOver: the button that declines an invitation to a squabble."))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private static func invitedBy(_ invitation: SquabbleInvitation) -> String {
        invitation.invitedByName.isEmpty
            ? String(localized: "You're invited. Nobody's paying for you, though.", comment: "Home: under an invitation whose inviter's account is gone.")
            : String(localized: "\(invitation.invitedByName) wants you in", comment: "Home: under an invitation to a squabble; the inviter's name.")
    }

    private func join(_ invitation: SquabbleInvitation) async {
        joining = invitation.id
        defer { joining = nil }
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
        } catch {
            failure = error.localizedDescription
        }
    }
}
