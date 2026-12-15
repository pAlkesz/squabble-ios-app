import SwiftUI

/// Scrolls just enough to show the row being edited above whatever covers the bottom of the
/// scroll view: the app's own number pad in a `safeAreaBar`, or the system keyboard. Both grow
/// the scroll view's bottom inset. `ScrollViewReader.scrollTo` can't do this: it counts the area
/// under a bar as visible, so a row hidden behind the pad already looks "in view".
///
/// Put `keepsEditedRowVisible(_:)` on the `ScrollView` and `editableRow(_:)` on each row.
extension View {
    func keepsEditedRowVisible(_ activeID: String?) -> some View {
        modifier(KeepsEditedRowVisible(activeID: activeID))
    }

    func editableRow(_ id: String) -> some View {
        modifier(EditableRowFrame(id: id))
    }
}

/// Where the rows are and how the scroll view sits, kept outside SwiftUI's state: they change on
/// every scrolled frame, and nothing needs to redraw for them.
@MainActor
final class EditedRowTracker {
    var frames: [String: CGRect] = [:]
    var geometry: ScrollGeometry?
}

extension EnvironmentValues {
    @Entry var editedRowTracker: EditedRowTracker? = nil
}

private struct KeepsEditedRowVisible: ViewModifier {
    let activeID: String?

    @State private var position = ScrollPosition()
    @State private var tracker = EditedRowTracker()
    @State private var pendingReveal: Task<Void, Never>?

    /// Room left between the row and the pad or keyboard, so it isn't under the bar's fade.
    private static let margin: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .environment(\.editedRowTracker, tracker)
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollGeometry.self, of: { $0 }) { old, new in
                tracker.geometry = new
                // The pad or the keyboard is coming up (or growing). Going from the keyboard to
                // the pad, the inset swells past both while one slides out and the other in, then
                // shrinks back: a reveal waits for it to settle, or it scrolls up for the swell
                // and drops back down after.
                let change = new.contentInsets.bottom - old.contentInsets.bottom
                if change > 1 || (abs(change) > 0.5 && pendingReveal != nil) { scheduleReveal() }
            }
            .onChange(of: activeID) { scheduleReveal() }
            // The system scrolls a focused text field into view itself as the keyboard comes up,
            // just enough to show the field, and that lands after ours: show the row again.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                scheduleReveal()
            }
    }

    /// Once things hold still: the inset grows a step at a time while the pad slides in, and
    /// scrolling at each step, from frames the last scroll hadn't moved yet, overshot.
    private func scheduleReveal() {
        pendingReveal?.cancel()
        pendingReveal = Task {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            pendingReveal = nil
            reveal()
        }
    }

    private func reveal() {
        guard let activeID, let frame = tracker.frames[activeID], let geometry = tracker.geometry else { return }
        // Row frames are measured from the top of the visible area, just under the bar, and move
        // with the content; the container size already leaves out the insets (the bar on top,
        // the pad or keyboard below), so what's in view is the container's height from zero.
        let visibleTop = Self.margin
        let visibleBottom = geometry.containerSize.height - Self.margin
        let delta: CGFloat
        if frame.maxY > visibleBottom {
            delta = frame.maxY - visibleBottom
        } else if frame.minY < visibleTop {
            delta = frame.minY - visibleTop
        } else {
            return
        }
        let lowest = -geometry.contentInsets.top
        let highest = max(lowest, geometry.contentSize.height - geometry.containerSize.height - geometry.contentInsets.top)
        let target = min(max(geometry.contentOffset.y + delta, lowest), highest)
        // `scrollTo(y:)` counts from where the content rests under the top bar, not from the
        // raw offset, which starts at minus the top inset.
        withAnimation(.snappy) { position.scrollTo(y: target + geometry.contentInsets.top) }
    }
}

private struct EditableRowFrame: ViewModifier {
    let id: String
    @Environment(\.editedRowTracker) private var tracker

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .scrollView) }) { frame in
                tracker?.frames[id] = frame
            }
            .onDisappear { tracker?.frames[id] = nil }
    }
}
