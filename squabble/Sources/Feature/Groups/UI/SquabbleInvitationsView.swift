import SwiftUI

/// Every open invitation, newest first, pushed from home's Invitations tile (docs/specs/groups.md,
/// "Where invitations show"). A row opens the invitation like on home; Select turns the rows
/// into checkboxes, to decline or join several at once. With none left it stays, empty, rather
/// than popping itself: going back from an invitation just joined landed here and then jumped.
struct SquabbleInvitationsView: View {
    @Environment(GroupsStore.self) private var groups
    @State private var isSelecting = false
    @State private var selection: Set<String> = []
    @State private var isJoining = false
    @State private var isConfirmingDecline = false
    @State private var failure: String?

    var body: some View {
        // Filling the page either way: a scroll view with nothing in it took no room, and the
        // backdrop and empty state around it went with it, leaving the page black.
        ZStack {
            if groups.invitations.isEmpty {
                empty
                    .transition(.opacity)
            } else {
                ScrollView { list }
                    // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
                    .scrollEdgeEffectStyle(.soft, for: .top)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.snappy, value: groups.invitations.isEmpty)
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
            if ids.isEmpty, !isJoining { withAnimation(.snappy) { isSelecting = false } }
        }
    }

    private var list: some View {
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

    private var empty: some View {
        ContentUnavailableView {
            Label {
                Text("No invitations", comment: "Invitations page: title when every invitation has been answered.")
            } icon: {
                Image(systemName: "envelope.open")
            }
        } description: {
            Text("Nobody wants you right now. Give it time.", comment: "Invitations page: under the title when there are no invitations left.")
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
                    // One colour for both symbols, dimmed by opacity: a colour change isn't part of
                    // the symbol's replace animation and snapped bright once it had played.
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .opacity(isSelected ? 1 : 0.5)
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

    /// Each state is its own toolbar item, not one button whose label changes: the bar only
    /// animates items coming and going, so a changed label just snapped.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isSelecting {
            if allSelected {
                ToolbarItem(placement: .topBarLeading) {
                    barButton(Text("Deselect all", comment: "Invitations page: clears the selection.")) {
                        selection = []
                    }
                }
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    barButton(Text("Select all", comment: "Invitations page: selects every invitation.")) {
                        selection = Set(groups.invitations.map(\.id))
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                barButton(Text("Done", comment: "Invitations page: leaves selection mode.")) {
                    isSelecting = false
                    selection = []
                }
            }
        } else if !groups.invitations.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                barButton(Text("Select", comment: "Invitations page: turns the rows into checkboxes, to answer several at once.")) {
                    isSelecting = true
                }
            }
        }
    }

    /// A styled label: toolbar buttons take the accent colour and ignore `.tint`.
    private func barButton(_ title: Text, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            title.foregroundStyle(.white)
        }
        .disabled(isJoining)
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
