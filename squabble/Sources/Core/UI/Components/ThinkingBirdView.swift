import SwiftUI

/// The logo bird with a thought bubble holding a symbol: what a full-screen placeholder
/// (`SquabblePlaceholder`) shows above its words. The bubble rises off the bird's head, clear
/// of the receipt in its beak, and pops in a beat after the bird, smallest dot first.
/// Reduce Motion: everything fades in together.
struct ThinkingBirdView: View {
    let systemImage: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = 0

    var body: some View {
        // Laid out by hand in a fixed frame: the bubble's place depends on where the bird's
        // head and receipt are drawn, not on any stacking.
        ZStack {
            SquabLogoView(color: .white)
                .frame(width: 112)
                .position(x: 66, y: 139)
                .opacity(stage >= 1 ? 1 : 0)
                .scaleEffect(stage >= 1 || reduceMotion ? 1 : 0.85, anchor: .bottom)
            // Three dots on a gentle curve, steepening as they grow, like a drawn thought
            // bubble's trail; the first clear of the receipt, the last close under the bubble.
            ForEach(Self.trail.indices, id: \.self) { index in
                let dot = Self.trail[index]
                bubble(Circle().frame(width: dot.size, height: dot.size), from: 2 + index)
                    .position(dot.center)
            }
            bubble(
                Image(systemName: systemImage)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 66, height: 66)
                    .glassEffect(.regular, in: .circle),
                from: 2 + Self.trail.count
            )
            .position(x: 150, y: 37)
        }
        .frame(width: 200, height: 180)
        // The bird, not the whole picture, sits over the centred words.
        .offset(x: 28)
        .foregroundStyle(.white)
        .accessibilityHidden(true)
        .task { await play() }
    }

    private static let trail: [(center: CGPoint, size: CGFloat)] = [
        (CGPoint(x: 110, y: 96), 6),
        (CGPoint(x: 119, y: 87), 9),
        (CGPoint(x: 127, y: 74), 12),
    ]

    private func bubble(_ content: some View, from step: Int) -> some View {
        content
            .scaleEffect(stage >= step || reduceMotion ? 1 : 0.3)
            .opacity(stage >= step ? 1 : 0)
    }

    private func play() async {
        guard stage == 0 else { return }
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.3)) { stage = 2 + Self.trail.count }
            return
        }
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { stage = 1 }
        for next in 2...(1 + Self.trail.count + 1) {
            try? await Task.sleep(for: .milliseconds(next == 2 ? 300 : 110))
            withAnimation(.spring(duration: 0.35, bounce: 0.45)) { stage = next }
        }
    }
}

#Preview {
    ZStack {
        QuietBackdrop(tone: .invitations)
        ThinkingBirdView(systemImage: "envelope.open")
    }
}
