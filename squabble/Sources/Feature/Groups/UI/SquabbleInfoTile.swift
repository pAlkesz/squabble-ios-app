import SwiftUI

/// One of the three buttons under a squabble's name on its info page: an icon over a one-line
/// label, as in Revolut's group settings. One line only, so the icons and labels of all three
/// sit at the same height.
struct SquabbleInfoTile<Icon: View>: View {
    let title: Text
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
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
        .buttonStyle(.plain)
    }
}

extension SquabbleInfoTile where Icon == Image {
    init(title: Text, systemImage: String, action: @escaping () -> Void) {
        self.init(title: title, action: action) { Image(systemName: systemImage) }
    }
}
