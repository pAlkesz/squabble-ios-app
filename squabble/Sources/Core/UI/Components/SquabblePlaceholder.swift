import SwiftUI

/// What a page shows in full when it has nothing to show: empty, gone, or failed to load. The
/// thinking bird with the page's symbol, a title and a line under it, and optionally a button.
/// Used for every full-screen placeholder instead of `ContentUnavailableView`, which read as
/// plain system chrome. Fills the space it's given; the page's backdrop shows through.
struct SquabblePlaceholder<Actions: View>: View {
    let systemImage: String
    let title: Text
    let message: Text
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 22) {
            ThinkingBirdView(systemImage: systemImage)
            VStack(spacing: 8) {
                title
                    .font(.system(.title2, design: .rounded, weight: .bold))
                message
                    .font(.body)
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
        .ignoresSafeArea(.container, edges: .vertical)
    }
}

extension SquabblePlaceholder where Actions == EmptyView {
    init(systemImage: String, title: Text, message: Text) {
        self.init(systemImage: systemImage, title: title, message: message) { EmptyView() }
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
