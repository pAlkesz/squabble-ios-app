import SwiftUI

/// One card of squabble rows, each pushing its squabble, with an optional header and a
/// long-press menu per row. The full list and the archived page are made of these.
struct SquabbleListCard<Menu: View>: View {
    let groups: [SquabbleGroup]
    var title: Text?
    @ViewBuilder var menu: (SquabbleGroup) -> Menu

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SquabbleSectionHeader(title)
            }
            LazyVStack(spacing: 0) {
                ForEach(groups) { group in
                    NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                        SquabbleRow(group: group, secondaryOpacity: 0.8)
                    }
                    .buttonStyle(.plain)
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                    .contextMenu { menu(group) }
                    .transition(SquabbleRow.arrival)
                }
            }
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }
}

extension SquabbleListCard where Menu == EmptyView {
    init(groups: [SquabbleGroup], title: Text? = nil) {
        self.init(groups: groups, title: title) { _ in EmptyView() }
    }
}
