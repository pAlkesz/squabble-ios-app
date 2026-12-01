import SwiftUI

/// The moment a payment brings the user to zero in a squabble: a "SETTLED" rubber stamp thumped
/// over the chat with a heavy haptic, like the membership card's "APPROVED", then gone. Reduce
/// Motion fades it instead.
struct SettledStamp: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isStamped = false
    @State private var isFading = false

    var body: some View {
        Text("SETTLED", comment: "Settle up: the rubber stamp shown when a payment brings the user to zero.")
            .font(.system(size: 44, weight: .black, design: .monospaced))
            .tracking(4)
            .foregroundStyle(Color.backdropTop)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.backdropTop, lineWidth: 5)
            }
            .rotationEffect(.degrees(-12))
            .scaleEffect(isStamped || reduceMotion ? 1 : 2.6)
            .opacity(isStamped && !isFading ? 1 : 0)
            .allowsHitTesting(false)
            .sensoryFeedback(.impact(weight: .heavy), trigger: isStamped) { _, new in new }
            .task { await play() }
            .accessibilityElement()
            .accessibilityLabel(Text("You're settled up", comment: "The user's balance in a squabble: exactly zero."))
    }

    private func play() async {
        // The sheet goes first; the stamp lands on the chat once it's out of the way.
        try? await Task.sleep(for: .seconds(0.45))
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.35)) { isStamped = true }
        try? await Task.sleep(for: .seconds(1.4))
        withAnimation(.easeIn(duration: 0.35)) { isFading = true }
        try? await Task.sleep(for: .seconds(0.4))
        onFinished()
    }
}
