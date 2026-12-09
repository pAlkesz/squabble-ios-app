import SwiftUI

/// A search field for a tab root's toolbar, drawn like home's search pill and
/// filling the bar. Revolut-style: focusing it makes the search active, the hint turns into what
/// it searches, and the page swaps its other toolbar items for a `SearchCloseButton` and shows
/// results over itself (`SearchResultsLayer`). Only that button ends the search, so scrolling
/// the results away from the keyboard keeps them. `.searchable` can't do this at the top on
/// iPhone: its `.toolbarPrincipal` placement falls back to the drawer under the bar.
struct ToolbarSearchField: View {
    @Binding var text: String
    @Binding var isActive: Bool
    /// What can be searched, shown once the field is focused ("Name or @handle").
    let activePrompt: Text
    /// Set from outside: a toolbar item takes its content's natural width, so `maxWidth:
    /// .infinity` would shrink it to the prompt instead (see `width(in:besideItems:)`).
    let width: CGFloat
    /// Owned by the page, so its `SearchCloseButton` can drop the keyboard first.
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .accessibilityHidden(true)
            TextField(text: $text, prompt: prompt.foregroundStyle(.white.opacity(0.75))) {
                prompt
            }
            .focused(isFocused)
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
        .frame(width: width, height: 40)
        .contentShape(.capsule)
        // The tap starts the search too: a field in the bar's centred slot doesn't report its
        // focus (Squabbles' leading one does).
        .simultaneousGesture(TapGesture().onEnded { activate() })
        // Its own glass: the page hides the bar's shared one behind it.
        .glassEffect(.regular.interactive(), in: .capsule)
        .onChange(of: isFocused.wrappedValue) { _, focused in
            if focused { activate() }
        }
        .onChange(of: isActive) { _, active in
            if !active { isFocused.wrappedValue = false }
        }
        // A page may move the field to another toolbar slot as the search starts, which makes
        // it a new view: keep the keyboard up.
        .onAppear {
            if isActive { isFocused.wrappedValue = true }
        }
    }

    /// What's left of a page `pageWidth` wide for a leading field beside `items` glass buttons
    /// (44 pt each, 12 pt apart) inside the bar's 16 pt margins. Two buttons share one capsule a
    /// little wider than that, and a field that leaves the bar too little room goes into its
    /// overflow menu along with the buttons, so they get some slack (measured on iOS 27).
    static func width(in pageWidth: CGFloat, besideItems items: Int) -> CGFloat {
        max(120, pageWidth - 2 * 16 - CGFloat(items) * (44 + 12) - (items > 1 ? 14 : 0))
    }

    private func activate() {
        isFocused.wrappedValue = true
        guard !isActive else { return }
        withAnimation(.snappy) { isActive = true }
    }

    /// Plain "Search" at rest: the tab already says what's being searched.
    private var prompt: Text {
        isActive ? activePrompt : Text("Search", comment: "Home: placeholder of the search bar in the top bar.")
    }
}
