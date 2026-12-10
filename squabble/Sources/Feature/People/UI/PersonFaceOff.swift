import SwiftUI

/// The top of a person's page: the user and them facing each other, with what's owed between
/// them on a line whose dashes run the way the money has to go. Square, they lean in instead.
/// The avatars slide in from the sides when the page opens.
struct PersonFaceOff: View {
    let me: Avatar
    let person: Person
    let direction: PersonStanding.Direction
    /// The total between them, without its sign; nil while square.
    let amount: String?
    let color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasEntered = false

    private static let avatarSize: CGFloat = 84
    private static let sideWidth: CGFloat = 104

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            side(edge: .leading) {
                Text("You", comment: "Person page: label under the user's own avatar, facing the person's.")
            }
            middle
                .frame(maxWidth: .infinity)
                .frame(height: Self.avatarSize)
                .opacity(hasEntered ? 1 : 0)
            side(edge: .trailing) {
                VStack(spacing: 2) {
                    Text(verbatim: person.displayName)
                        .lineLimit(2)
                    if let handle = person.handle {
                        Text(verbatim: handle.description)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .onAppear {
            guard !hasEntered else { return }
            if reduceMotion {
                hasEntered = true
            } else {
                withAnimation(.spring(duration: 0.7, bounce: 0.3).delay(0.1)) { hasEntered = true }
            }
        }
    }

    private func side(edge: HorizontalEdge, @ViewBuilder label: () -> some View) -> some View {
        let isMe = edge == .leading
        // Square, they lean towards each other; otherwise they square up.
        let lean: Double = direction == .square ? 10 : 4
        return VStack(spacing: 8) {
            AvatarView(isMe ? me : person.avatar, size: Self.avatarSize)
            .shadow(color: color.opacity(0.45), radius: 18)
            .rotationEffect(.degrees(isMe ? lean : -lean))
            label()
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .frame(width: Self.sideWidth)
        .offset(x: hasEntered ? 0 : (isMe ? -60 : 60))
        .opacity(hasEntered ? 1 : 0)
    }

    @ViewBuilder
    private var middle: some View {
        if let amount, direction != .square {
            VStack(spacing: 6) {
                Text(verbatim: amount)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                MoneyFlowLine(color: color, pointsRight: direction == .youOwe)
                    .frame(height: 14)
                Group {
                    if direction == .youOwe {
                        Text("you owe", comment: "Person page: under the line from the user's avatar to the person's, when the user owes them.")
                    } else {
                        Text("owes you", comment: "Person page: under the line from the person's avatar to the user's, when they owe the user.")
                    }
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.7))
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "equal")
                    .font(.title3.weight(.bold))
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular, in: .circle)
                Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing.")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    private var accessibilityText: Text {
        let name = person.displayName
        switch direction {
        case .owesYou:
            return Text("\(name) owes you \(amount ?? "")", comment: "Person page: VoiceOver label of the face-off when the person owes the user; their name, then the amount.")
        case .youOwe:
            return Text("You owe \(name) \(amount ?? "")", comment: "Person page: VoiceOver label of the face-off when the user owes the person; their name, then the amount.")
        case .square:
            return Text("You and \(name) are all square", comment: "Person page: VoiceOver label of the face-off when nobody owes anybody; their name.")
        }
    }
}

/// A dashed line ending in an arrowhead, its dashes marching towards it.
private struct MoneyFlowLine: View {
    let color: Color
    let pointsRight: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            Canvas { canvas, size in
                let midY = size.height / 2
                let head: CGFloat = 6
                let start = pointsRight ? 0 : size.width
                let end = pointsRight ? size.width : 0
                let direction: CGFloat = pointsRight ? 1 : -1

                var line = Path()
                line.move(to: CGPoint(x: start, y: midY))
                line.addLine(to: CGPoint(x: end - direction * head, y: midY))
                let phase = reduceMotion ? 0 : -context.date.timeIntervalSinceReferenceDate * 18
                canvas.stroke(
                    line,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 7], dashPhase: phase)
                )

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
