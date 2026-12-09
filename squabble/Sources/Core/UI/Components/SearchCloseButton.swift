import SwiftUI
import UIKit

/// The ✕ that takes the place of a tab root's other toolbar items while its
/// `ToolbarSearchField` is active: ends the search and forgets what was typed.
struct SearchCloseButton: View {
    @Binding var text: String
    @Binding var isActive: Bool
    /// The field's focus, shared through the page.
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
        Button {
            // The keyboard goes first: ending the search swaps the toolbar items, and a field
            // removed while focused takes the keyboard with it in one frame instead of a slide.
            isFocused.wrappedValue = false
            // A field in the bar's centred slot never reports its focus, so SwiftUI believes it's
            // already unfocused and the line above changes nothing there.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            Task { @MainActor in
                withAnimation(.snappy) {
                    text = ""
                    isActive = false
                }
            }
        } label: {
            Image(systemName: "xmark")
                .foregroundStyle(.white)
        }
        .accessibilityLabel(Text("Close search", comment: "Search: VoiceOver label of the button that ends the search."))
    }
}
