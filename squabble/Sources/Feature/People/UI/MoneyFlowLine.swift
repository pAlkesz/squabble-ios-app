import SwiftUI

/// A dashed line between two avatars: ending in an arrowhead with its dashes marching towards it
/// when money has to go that way, or still and headless when nothing does.
struct MoneyFlowLine: View {
    let color: Color
    /// Nil for no direction at all.
    let pointsRight: Bool?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || pointsRight == nil)) { context in
            Canvas { canvas, size in
                let midY = size.height / 2
                let head: CGFloat = pointsRight == nil ? 0 : 6
                let rightward = pointsRight ?? true
                let start = rightward ? 0 : size.width
                let end = rightward ? size.width : 0
                let direction: CGFloat = rightward ? 1 : -1

                var line = Path()
                line.move(to: CGPoint(x: start, y: midY))
                line.addLine(to: CGPoint(x: end - direction * head, y: midY))
                let isMoving = !reduceMotion && pointsRight != nil
                let phase = isMoving ? -context.date.timeIntervalSinceReferenceDate * 18 : 0
                canvas.stroke(
                    line,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 7], dashPhase: phase)
                )

                guard pointsRight != nil else { return }
                var arrow = Path()
                arrow.move(to: CGPoint(x: end - direction * head * 1.4, y: midY - head))
                arrow.addLine(to: CGPoint(x: end, y: midY))
                arrow.addLine(to: CGPoint(x: end - direction * head * 1.4, y: midY + head))
                canvas.stroke(arrow, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
