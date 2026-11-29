import SwiftUI
import UIKit

/// A sideways pan in one direction, for swiping a message to reply. UIKit's pan rather than a
/// SwiftUI `DragGesture`: that one claims every drag it sees, so it took vertical scrolls from
/// the chat too. This one only begins when the swipe goes mostly sideways the right way. It
/// takes precedence over the scroll view and iOS 26's swipe back from anywhere in the page, which
/// therefore wait for it to fail. The system's swipe back from the screen's edge stays.
struct ReplySwipeGesture: UIGestureRecognizerRepresentable {
    enum Direction {
        case leading, trailing
    }

    let direction: Direction
    /// How far it has gone in its direction, in points; never negative.
    let onChange: (CGFloat) -> Void
    /// Whether it was let go rather than cancelled.
    let onEnd: (_ isCompleted: Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.maximumNumberOfTouches = 1
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.direction = direction
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let sign: CGFloat = direction == .trailing ? 1 : -1
        switch recognizer.state {
        case .began, .changed:
            onChange(max(recognizer.translation(in: recognizer.view).x * sign, 0))
        case .ended:
            onEnd(true)
        case .cancelled, .failed:
            onEnd(false)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var direction: Direction = .trailing

        /// The system's own swipe back starts at the screen's edge; leave that strip to it.
        private static let edgeWidth: CGFloat = 24

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            let sideways = direction == .trailing ? velocity.x : -velocity.x
            guard sideways > 0, sideways > abs(velocity.y) * 1.2 else { return false }
            // Where the finger went down: by now it has already moved some way.
            let start = pan.location(in: nil).x - pan.translation(in: nil).x
            return direction == .leading || start > Self.edgeWidth
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            if other.view is UIScrollView, other is UIPanGestureRecognizer {
                return true
            }
            guard let navigation = navigationController(of: recognizer.view) else { return false }
            return other === navigation.interactiveContentPopGestureRecognizer
        }

        private func navigationController(of view: UIView?) -> UINavigationController? {
            var responder: UIResponder? = view
            while let next = responder {
                if let controller = next as? UIViewController {
                    return controller.navigationController ?? controller as? UINavigationController
                }
                responder = next.next
            }
            return nil
        }
    }
}
