import SwiftUI

/// Every open invitation, newest first, pushed from home's Invitations tile (docs/specs/groups.md,
/// "Where invitations show"). A row opens the invitation like on home; Select turns the rows
/// into checkboxes, to decline or join several at once. Pops itself once none are left.
struct SquabbleInvitationsView: View {
    @Environment(GroupsStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @State private var isSelecting = false
    @State private var selection: Set<String> = []
    @State private var isJoining = false
    @State private var isConfirmingDecline = false
    @State private var failure: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups.invitations) { invitation in
                    row(invitation)
                        .transition(SquabbleRow.arrival)
                }
            }
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .animation(SquabbleRow.reorder, value: groups.invitations.map(\.id))
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text("Invitations", comment: "Home: title of the tile listing invitations to squabbles."))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isSelecting)
        .toolbar { toolbar }
        .safeAreaBar(edge: .bottom) {
            if isSelecting { answerButtons }
        }
        .alert(
            Text("Not all of them worked", comment: "Invitations page: title of the alert when joining or declining some selected invitations failed."),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button(role: .cancel) {} label: { Text("OK", comment: "Alert dismiss button.") }
        } message: {
            Text(verbatim: failure ?? "")
        }
        .onChange(of: groups.invitations.map(\.id)) { _, ids in
            selection.formIntersection(ids)
            if ids.isEmpty, !isJoining { dismiss() }
        }
    }

    @ViewBuilder
    private func row(_ invitation: SquabbleInvitation) -> some View {
        if isSelecting {
            let isSelected = selection.contains(invitation.id)
            Button {
                withAnimation(.snappy) {
                    if isSelected { selection.remove(invitation.id) } else { selection.insert(invitation.id) }
                }
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isSelected ? Color.accentColor : .white.opacity(0.5))
                        .padding(.leading, 16)
                        .contentTransition(.symbolEffect(.replace))
                    SquabbleInvitationRow(invitation: invitation, secondaryOpacity: 0.8, showsOutline: false)
                }
                .contentShape(.rect)
            }
            // The check mark is the feedback: `.plain` dimmed the whole row on every tap.
            .buttonStyle(SelectionRowStyle())
            .disabled(isJoining)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            NavigationLink(value: HomeRoute.invitation(id: invitation.id)) {
                SquabbleInvitationRow(invitation: invitation, secondaryOpacity: 0.8, showsOutline: false)
            }
            .buttonStyle(.plain)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
                Button {
                    // Animated, the bar morphs the button between its two widths.
                    withAnimation(.snappy) {
                        selection = allSelected ? [] : Set(groups.invitations.map(\.id))
                    }
                } label: {
                    Group {
                        if allSelected {
                            Text("Deselect all", comment: "Invitations page: clears the selection.")
                        } else {
                            Text("Select all", comment: "Invitations page: selects every invitation.")
                        }
                    }
                    .foregroundStyle(.white)
                }
                .disabled(isJoining)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                withAnimation(.snappy) {
                    isSelecting.toggle()
                    selection = []
                }
            } label: {
                Group {
                    if isSelecting {
                        Text("Done", comment: "Invitations page: leaves selection mode.")
                    } else {
                        Text("Select", comment: "Invitations page: turns the rows into checkboxes, to answer several at once.")
                    }
                }
                .foregroundStyle(.white)
            }
            .disabled(isJoining)
        }
    }

    private var answerButtons: some View {
        HStack(spacing: 12) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Decline", comment: "Invitation page: turns the invitation down."),
                kind: .clear
            ) {
                isConfirmingDecline = true
            }
            .disabled(selected.isEmpty || isJoining)
            // On the button, so its popover points at it.
            .confirmationDialog(
                Text("Decline \(selected.count) invitations?", comment: "Invitations page: asks before turning down the selected invitations; the number is how many."),
                isPresented: $isConfirmingDecline,
                titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    declineSelected()
                } label: {
                    Text("Decline", comment: "Invitation page: turns the invitation down.")
                }
            } message: {
                Text("Nobody gets told. They'll just wonder.", comment: "Invitations page: under the question before declining several invitations.")
            }
            SquabbleGlassButton(
                title: LocalizedStringResource("Join", comment: "Invitation page: joins the squabble being looked into."),
                kind: .prominent,
                isLoading: isJoining
            ) {
                Task { await joinSelected() }
            }
            .disabled(selected.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
    }

    /// In the list's order, so they're answered top to bottom.
    private var selected: [SquabbleInvitation] {
        groups.invitations.filter { selection.contains($0.id) }
    }

    private var allSelected: Bool {
        !groups.invitations.isEmpty && selection.count == groups.invitations.count
    }

    /// One call each, one after another: joining needs the server, and a failure (deleted,
    /// full) only stops that one. Those that failed stay selected.
    private func joinSelected() async {
        isJoining = true
        var errors: [String] = []
        for invitation in selected {
            do {
                try await groups.accept(invitation)
                selection.remove(invitation.id)
            } catch {
                errors.append("\(invitation.name): \(error.localizedDescription)")
            }
        }
        isJoining = false
        finish(errors)
    }

    /// Cache first, like declining one: they go at once, offline too.
    private func declineSelected() {
        var errors: [String] = []
        for invitation in selected {
            do {
                try groups.decline(invitation)
                selection.remove(invitation.id)
            } catch {
                errors.append("\(invitation.name): \(error.localizedDescription)")
            }
        }
        finish(errors)
    }

    private func finish(_ errors: [String]) {
        if errors.isEmpty {
            withAnimation(.snappy) { isSelecting = false }
            if groups.invitations.isEmpty { dismiss() }
        } else {
            failure = errors.joined(separator: "\n")
        }
    }
}

/// A row that toggles without the pressed-state dimming.
private struct SelectionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
