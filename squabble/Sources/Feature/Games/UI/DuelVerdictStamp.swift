import SwiftUI

/// A verdict stamped on a duel, in the style of "APPROVED" and "SETTLED": thumped on with a heavy
/// haptic when it lands while the chat is open, simply there when it was decided before. Compact,
/// it's the one stamped across the bill's card in the chat.
struct DuelVerdictStamp: View {
    let duel: Duel
    /// Stamp it now, rather than show it already there.
    let animatesIn: Bool
    var isCompact = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isStamped = false

    var body: some View {
        if let result = duel.result {
            VStack(spacing: 2) {
                Text(verbatim: DuelText.stamp(result))
                    .font(.system(size: isCompact ? 13 : 20, weight: .black, design: .monospaced))
                    .tracking(isCompact ? 1 : 2)
                if let subline = DuelText.stampSubline(duel) {
                    Text(verbatim: subline)
                        .font(.system(size: isCompact ? 8 : 11, weight: .bold, design: .monospaced))
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(color(result))
            .padding(.horizontal, isCompact ? 8 : 12)
            .padding(.vertical, isCompact ? 4 : 6)
            // Solid behind the compact one, so it reads over the bill's own text.
            .background(isCompact ? Color.backdropDeep.opacity(0.85) : .clear, in: .rect(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(color(result), lineWidth: isCompact ? 2 : 3)
            }
            .rotationEffect(.degrees(-8))
            .scaleEffect(isStamped || reduceMotion || !animatesIn ? 1 : 2.4)
            .opacity(isStamped || !animatesIn ? 1 : 0)
            .sensoryFeedback(.impact(weight: .heavy), trigger: isStamped) { _, new in new && animatesIn }
            .task {
                guard animatesIn, !isStamped else { return }
                try? await Task.sleep(for: .seconds(0.6))
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.35)) { isStamped = true }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func color(_ result: Duel.Result) -> Color {
        switch result {
        case .defender: .backdropTop
        case .challenger: .onboardingRed
        case .draw: .onboardingAmber
        }
    }
}
