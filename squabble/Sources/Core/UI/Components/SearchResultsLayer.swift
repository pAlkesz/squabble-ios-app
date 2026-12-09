import SwiftUI

/// Search results over a tab root while its search is active, like Revolut's: a dark layer
/// reaching under the bars over the page, which keeps its place and blurs
/// (`blurredUnderSearch(_:)`). Not a material: its blur doesn't fade with the layer, it drops
/// off in one frame when the layer goes.
struct SearchResultsLayer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
            }
    }
}

extension View {
    /// The page under a `SearchResultsLayer`, frosted while the search is up; animates with it.
    func blurredUnderSearch(_ isSearchActive: Bool) -> some View {
        blur(radius: isSearchActive ? 24 : 0)
    }
}
