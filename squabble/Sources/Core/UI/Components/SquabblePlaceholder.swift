import SwiftUI

/// What a page shows in full when it has nothing to show: empty, gone, or failed to load. The
/// thinking bird with the page's symbol, a title and a line under it, and optionally a button.
/// Used for every full-screen placeholder instead of `ContentUnavailableView`, which read as
/// plain system chrome. Fills the space it's given; the page's backdrop shows through.
struct SquabblePlaceholder<Actions: View>: View {
    let systemImage: String
    let title: Text
    let message: Text
    /// Inside search results: smaller, still (it comes and goes as someone types), and centred
    /// in the space between the bar and the keyboard rather than on the screen.
    var isCompact = false
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: isCompact ? 14 : 22) {
            ThinkingBirdView(systemImage: systemImage, animatesIn: !isCompact)
                // Its picture is laid out by hand at one size, so it's scaled, then framed to match.
                .scaleEffect(isCompact ? 0.7 : 1)
                .frame(width: isCompact ? 140 : 200, height: isCompact ? 116 : 166)
            VStack(spacing: isCompact ? 6 : 8) {
                title
                    .font(.system(isCompact ? .headline : .title2, design: .rounded, weight: .bold))
                message
                    .font(isCompact ? .subheadline : .body)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            actions
                .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Centred on the screen, not the space under the bar: there it sat ~50 pt low and
        // read as off-centre. Not the keyboard's area, which it should still make way for.
        // Compact, with the keyboard up, the space left is what it's centred in.
        .ignoresSafeArea(.container, edges: isCompact ? [] : .vertical)
    }
}

extension SquabblePlaceholder where Actions == EmptyView {
    init(systemImage: String, title: Text, message: Text, isCompact: Bool = false) {
        self.init(systemImage: systemImage, title: title, message: message, isCompact: isCompact) { EmptyView() }
    }
}

#Preview {
    ZStack {
        QuietBackdrop(tone: .invitations)
        SquabblePlaceholder(
            systemImage: "envelope.open",
            title: Text(verbatim: "No invitations"),
            message: Text(verbatim: "Nobody wants you right now. Give it time.")
        )
    }
}
