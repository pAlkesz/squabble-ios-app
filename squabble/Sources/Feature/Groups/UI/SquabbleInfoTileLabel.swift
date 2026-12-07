import SwiftUI

/// What an info page tile looks like, whatever it does when tapped. One line only, so the
/// icons and labels of all three sit at the same height.
struct SquabbleInfoTileLabel<Icon: View>: View {
    let title: Text
    @ViewBuilder let icon: () -> Icon

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(spacing: 6) {
            icon()
                .font(.title3)
                .frame(height: 26)
            title
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .opacity(isEnabled ? 1 : 0.4)
        .frame(maxWidth: .infinity, minHeight: 72)
        .padding(.horizontal, 8)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        .contentShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }
}
