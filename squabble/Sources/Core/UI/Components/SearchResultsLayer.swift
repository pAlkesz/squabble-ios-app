import SwiftUI

/// Search results over a tab root while its search is active, like Revolut's: a dark frosted
/// layer reaching under the bars, so the page beneath keeps its place and filters.
struct SearchResultsLayer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(Color.black.opacity(0.45))
                    .ignoresSafeArea()
            }
    }
}
