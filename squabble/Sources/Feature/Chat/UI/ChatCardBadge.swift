import SwiftUI

/// A small sign on a chat card's corner, with its own tap (`ChatCardRow.badge`).
struct ChatCardBadge: Identifiable {
    let id: String
    let systemImage: String
    let accessibilityLabel: Text
    let onTap: () -> Void
}

struct ChatCardBadgeView: View {
    let badge: ChatCardBadge

    var body: some View {
        Button(action: badge.onTap) {
            Image(systemName: badge.systemImage)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.nudge)
                .frame(width: 30, height: 30)
                .glassEffect(.regular.interactive(), in: .circle)
                // A bigger target than it looks.
                .padding(6)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge.accessibilityLabel)
    }
}
