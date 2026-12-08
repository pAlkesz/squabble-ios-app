import SwiftUI

/// A search field for a toolbar's principal slot, drawn like home's search pill. `.searchable`
/// can't go there on iPhone: `.toolbarPrincipal` falls back to the drawer under the bar.
struct ToolbarSearchField: View {
    @Binding var text: String
    let prompt: Text

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .accessibilityHidden(true)
            TextField(text: $text, prompt: prompt.foregroundStyle(.white.opacity(0.75))) {
                prompt
            }
            .focused($isFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear", comment: "Bill form: button in the title field that empties it, for VoiceOver."))
            }
        }
        .foregroundStyle(.white)
        .tint(.white)
        .padding(.horizontal, 16)
        .frame(width: 220, height: 40)
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
        // The principal slot gets no glass of its own.
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
