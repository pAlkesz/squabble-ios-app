import SwiftUI

/// "EN GARDE!" slammed across the screen when someone challenges (docs/specs/games.md, "Starting
/// one"), before the quiz opens: a heavy thud, a moment's hold, gone. Reduce Motion fades it.
struct ChallengeSlam: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLanded = false
    @State private var isLeaving = false

    var body: some View {
        ZStack {
            Color.black.opacity(isLanded && !isLeaving ? 0.45 : 0)
                .ignoresSafeArea()
            Text("EN GARDE!", comment: "Challenge duel: slammed across the screen when someone challenges a bill. Upper case.")
                .font(.system(size: 52, weight: .black, design: .rounded))
                .italic()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(Color.nudge)
                .shadow(color: .black.opacity(0.5), radius: 0, x: 4, y: 4)
                .padding(.horizontal, 24)
                .rotationEffect(.degrees(-6))
                .scaleEffect(isLanded || reduceMotion ? 1 : 3)
                .opacity(isLanded && !isLeaving ? 1 : 0)
        }
        .allowsHitTesting(false)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: isLanded) { _, new in new }
        .accessibilityAddTraits(.isHeader)
        .task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.28, bounce: 0.3)) { isLanded = true }
            try? await Task.sleep(for: .seconds(0.9))
            withAnimation(.easeIn(duration: 0.2)) { isLeaving = true }
            try? await Task.sleep(for: .seconds(0.2))
            onFinished()
        }
    }
}
