import SwiftUI

/// One of the three square-ish buttons under a squabble's name on its info page: an icon over
/// a short label, as in Revolut's group settings.
struct SquabbleInfoTile: View {
    let title: Text
    let systemImage: String
    var detail: Text?
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .frame(height: 28)
                VStack(spacing: 0) {
                    title
                        .font(.subheadline.weight(.semibold))
                    if let detail {
                        detail
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.4))
            .frame(maxWidth: .infinity, minHeight: 88)
            .padding(.horizontal, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .contentShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
    }
}
