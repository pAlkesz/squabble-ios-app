import SwiftUI

/// Opened from Report in a message's long-press menu, or Report an issue on a squabble's info
/// page: pick what's wrong, add a few words for the vague reasons if wanted, then send. Nothing
/// is written until Send report.
struct ChatReportSheet: View {
    enum Subject {
        case message
        /// Its name or picture, or wrong numbers.
        case squabble
    }

    var subject: Subject = .message
    let onReport: (ChatReport) -> Void

    @State private var reason: ChatReportReason?
    @State private var note = ""
    @FocusState private var isNoteFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                // A native section, so the question and the note sit where iOS puts a header and
                // a footer, as in the app's other lists.
                List {
                    Section {
                        ForEach(ChatReportReason.reasons(for: subject)) { reason in
                            row(reason)
                                // The account screen's cards: the system's grey rows read as a
                                // different surface on these backdrops.
                                .listRowBackground(Color.white.opacity(0.08))
                                .listRowSeparatorTint(.white.opacity(0.12))
                                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                        }
                    } header: {
                        switch subject {
                        case .message:
                            Text("What's wrong with this message?", comment: "Report sheet: question above the list of reasons.")
                        case .squabble:
                            Text("What's wrong with this squabble?", comment: "Report sheet, from a squabble's info page: question above the list of reasons (its name or picture).")
                        }
                    } footer: {
                        Group {
                            switch subject {
                            case .message:
                                Text("We'll take a look. The author won't know it was you.", comment: "Report sheet: note under the reasons.")
                            case .squabble:
                                Text("We'll take a look. Nobody will know it was you.", comment: "Report sheet, from a squabble's info page: note under the reasons.")
                            }
                        }
                        .foregroundStyle(.white.opacity(0.7))
                    }
                    if let reason, reason.takesNote {
                        noteSection(for: reason)
                    }
                }
                .animation(.snappy, value: reason)
                // The list doesn't bring the note above the keyboard and the Send bar by itself.
                .onChange(of: isNoteFocused) { _, isFocused in
                    if isFocused { revealNote(with: proxy) }
                }
                .onChange(of: note) {
                    if isNoteFocused { revealNote(with: proxy, delay: .zero) }
                }
                .scrollContentBackground(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .navigationTitle(subject == .message
                    ? Text("Report message", comment: "Report sheet: title.")
                    : Text("Report squabble", comment: "Report sheet, from a squabble's info page: title."))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .safeAreaBar(edge: .bottom) { sendButton }
            }
        }
        .foregroundStyle(.white)
        .presentationDetents([.large])
        .presentationBackground(Color.backdropDeep)
        .sensoryFeedback(.selection, trigger: reason)
    }

    private func row(_ reason: ChatReportReason) -> some View {
        let isSelected = reason == self.reason
        return Button {
            self.reason = reason
        } label: {
            HStack(spacing: 14) {
                Image(systemName: reason.systemImage)
                    .font(.body.weight(.medium))
                    .frame(width: 22)
                Text(reason.title)
                Spacer(minLength: 8)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.white : .white.opacity(0.35))
            }
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func noteSection(for reason: ChatReportReason) -> some View {
        Section {
            TextField(text: $note, axis: .vertical) {
                if reason == .technical {
                    Text("Which bill, and what looks off? (optional)", comment: "Report sheet: placeholder of the note field for a calculation error or bug.")
                } else {
                    Text("Tell us what's going on (optional)", comment: "Report sheet: placeholder of the note field for 'Something else'.")
                }
            }
            .lineLimit(3...6)
            .focused($isNoteFocused)
            .onChange(of: note) { _, text in
                if text.count > ChatReport.maxNoteLength { note = String(text.prefix(ChatReport.maxNoteLength)) }
            }
            .padding(.vertical, 10)
            .listRowBackground(Color.white.opacity(0.08))
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .id(Self.noteID)
        }
    }

    private static let noteID = "note"

    /// Waits for the keyboard's inset to land before scrolling, the first time.
    private func revealNote(with proxy: ScrollViewProxy, delay: Duration = .milliseconds(350)) {
        Task {
            try? await Task.sleep(for: delay)
            withAnimation(.snappy) { proxy.scrollTo(Self.noteID, anchor: .bottom) }
        }
    }

    private var sendButton: some View {
        Button {
            guard let reason else { return }
            onReport(ChatReport(reason: reason, note: note))
            dismiss()
        } label: {
            Text("Send report", comment: "Report sheet: button that sends the report.")
        }
        .buttonStyle(.squabblePrimary)
        .disabled(reason == nil)
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: 560)
    }
}
