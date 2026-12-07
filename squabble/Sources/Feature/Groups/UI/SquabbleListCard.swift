import SwiftUI

/// One card of squabble rows, each pushing its squabble, with an optional header and a
/// long-press menu per row. The full list and the archived page are made of these; the full
/// list's card also holds invitations, which push the invitation page and have no menu.
struct SquabbleListCard<Menu: View>: View {
    let entries: [SquabbleListEntry]
    var title: Text?
    @ViewBuilder var menu: (SquabbleGroup) -> Menu

    init(groups: [SquabbleGroup], title: Text? = nil, @ViewBuilder menu: @escaping (SquabbleGroup) -> Menu) {
        self.init(entries: groups.map(SquabbleListEntry.group), title: title, menu: menu)
    }

    init(entries: [SquabbleListEntry], title: Text? = nil, @ViewBuilder menu: @escaping (SquabbleGroup) -> Menu) {
        self.entries = entries
        self.title = title
        self.menu = menu
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SquabbleSectionHeader(title)
            }
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    switch entry {
                    case .group(let group):
                        NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                            SquabbleRow(group: group, secondaryOpacity: 0.8)
                        }
                        .buttonStyle(.plain)
                        .contentShape(.contextMenuPreview, .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                        .contextMenu { menu(group) }
                        .transition(SquabbleRow.arrival)
                    case .invitation(let invitation):
                        NavigationLink(value: HomeRoute.invitation(id: invitation.id)) {
                            SquabbleInvitationRow(invitation: invitation, secondaryOpacity: 0.8)
                        }
                        .buttonStyle(.plain)
                        .transition(SquabbleRow.arrival)
                    }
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
