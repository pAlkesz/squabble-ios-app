import SwiftUI

/// Uncovers a view from its top edge down, in place and fully opaque, like a drawer opening
/// under the row above it. A move or fade would show the rows half see-through, sliding out
/// from behind the row they belong to.
struct RevealTransition: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.mask(alignment: .top) {
            Rectangle()
                .scaleEffect(x: 1, y: phase.isIdentity ? 1 : 0, anchor: .top)
        }
    }
}

extension Transition where Self == RevealTransition {
    static var reveal: RevealTransition { RevealTransition() }
}
