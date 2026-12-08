import SwiftUI

/// A section of home: a card with its title inside, top-left in a quiet colour, and its rows
/// below — the layout Revolut's home uses. With a destination, the title gets a chevron and
/// a "See all" closes the card, both leading there (a pushed page or another tab). "See all" only shows when the card holds
/// back some rows (`hasMore`); the chevron always leads there.
struct HomeTile<Content: View>: View {
    let title: Text
    var destination: HomeTileDestination?
    @Environment(\.selectTab) private var selectTab
    var hasMore = true
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            content
            if let destination, hasMore {
                link(to: destination) {
                    Text("See all", comment: "Home: button at the bottom of a tile that opens the full list.")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .contentShape(.rect)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    @ViewBuilder
    private var header: some View {
        let label = HStack(spacing: 4) {
            title
            if destination != nil {
                // Smaller than the title, as Revolut's.
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.white.opacity(0.6))
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .accessibilityAddTraits(.isHeader)

        if let destination {
            link(to: destination) { label.contentShape(.rect) }
        } else {
            label
        }
    }

    @ViewBuilder
    private func link(to destination: HomeTileDestination, @ViewBuilder label: () -> some View) -> some View {
        switch destination {
        case .page(let route):
            NavigationLink(value: route, label: label)
                .buttonStyle(.plain)
        case .tab(let tab):
            Button(action: { selectTab(tab) }, label: label)
                .buttonStyle(.plain)
        }
    }
}
