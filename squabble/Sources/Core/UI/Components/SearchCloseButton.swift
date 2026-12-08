import SwiftUI

/// The ✕ that takes the place of a tab root's other toolbar items while its
/// `ToolbarSearchField` is active: ends the search and forgets what was typed.
struct SearchCloseButton: View {
    @Binding var text: String
    @Binding var isActive: Bool

    var body: some View {
        // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
        Button {
            withAnimation(.snappy) {
                text = ""
                isActive = false
            }
        } label: {
            Image(systemName: "xmark")
                .foregroundStyle(.white)
        }
        .accessibilityLabel(Text("Close search", comment: "Search: VoiceOver label of the button that ends the search."))
    }
}
