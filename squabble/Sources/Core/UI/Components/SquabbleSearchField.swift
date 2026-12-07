import SwiftUI

/// A search field that sits in a page's content, for pages where something has to come
/// between the title and the search (the add members sheet's line under its title), which the
/// system's `.searchable` can't do. Looks like the system's: a glass capsule.
struct SquabbleSearchField: View {
    @Binding var text: String
    let prompt: Text

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.medium))
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityHidden(true)
            TextField(text: $text, prompt: prompt.foregroundStyle(.white.opacity(0.5))) {
                prompt
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear search", comment: "Search field: VoiceOver label of the button that empties it."))
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: .capsule)
    }
}
