import SwiftUI

/// The top of a person's page: the user and them facing each other, with what's owed between
/// them on lines whose dashes run the way the money has to go. Owing each other in different
/// squabbles shows two lanes, one each way, never netted: nobody pays the difference across
/// squabbles. Square, a still line with no arrow, and they lean in. Their status label sits under
/// their avatar. The avatars slide in from the sides when the page opens.
struct PersonFaceOff: View {
    /// One direction of money between the two, totalled over the squabbles where it goes that way.
    struct Lane: Equatable, Identifiable {
        /// `.youOwe` or `.owesYou`.
        let direction: PersonStanding.Direction
        /// Without its sign.
        let amount: String
        let color: Color

        var id: String { amount + (direction == .youOwe ? "→" : "←") }
    }

    let me: Avatar
    let person: Person
    /// Empty while square; you-owe first.
    let lanes: [Lane]
    let habit: PaymentHabit?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasEntered = false

    private static let avatarSize: CGFloat = 84
    /// Wide enough for the status label on two lines.
    private static let sideWidth: CGFloat = 112

    var body: some View {
        // The lanes centre on the avatars, not on the avatars with their labels.
        HStack(alignment: .avatarCenter, spacing: 4) {
            side(isMe: true) {
                Text("You", comment: "Person page: label under the user's own avatar, facing the person's.")
                    .font(.subheadline.weight(.semibold))
            }
            middle
                .frame(maxWidth: .infinity)
                .opacity(hasEntered ? 1 : 0)
            side(isMe: false) {
                if let habit {
                    PaymentHabitBadge(habit: habit)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
        }
        .foregroundStyle(.white)
        .animation(.snappy, value: habit)
        .animation(.snappy, value: lanes)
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

    private func side(isMe: Bool, @ViewBuilder label: () -> some View) -> some View {
        // Square, they lean towards each other; otherwise they square up.
        let lean: Double = lanes.isEmpty ? 10 : 4
        return VStack(spacing: 10) {
            AvatarView(isMe ? me : person.avatar, size: Self.avatarSize)
                .shadow(color: glow.opacity(0.45), radius: 18)
                .rotationEffect(.degrees(isMe ? lean : -lean))
                .alignmentGuide(.avatarCenter) { $0[VerticalAlignment.center] }
            label()
        }
        .frame(width: Self.sideWidth)
        .offset(x: hasEntered ? 0 : (isMe ? -60 : 60))
        .opacity(hasEntered ? 1 : 0)
    }

    @ViewBuilder
    private var middle: some View {
        if lanes.isEmpty {
            lane(
                title: Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing."),
                caption: Text("nobody owes anybody", comment: "Person page: under the still line between the user's avatar and the person's, when they're square."),
                color: .white,
                pointsRight: nil,
                size: 24
            )
        } else {
            VStack(spacing: 12) {
                ForEach(lanes) { lane in
                    self.lane(
                        title: Text(verbatim: lane.amount),
                        caption: lane.direction == .youOwe
                            ? Text("you owe", comment: "Person page: under the line from the user's avatar to the person's, when the user owes them.")
                            : Text("owes you", comment: "Person page: under the line from the person's avatar to the user's, when they owe the user."),
                        color: lane.color,
                        pointsRight: lane.direction == .youOwe,
                        size: lanes.count > 1 ? 20 : 26
                    )
                }
            }
        }
    }

    private func lane(title: Text, caption: Text, color: Color, pointsRight: Bool?, size: CGFloat) -> some View {
        VStack(spacing: 4) {
            title
                .font(.system(size: size, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            MoneyFlowLine(color: pointsRight == nil ? .white.opacity(0.5) : color, pointsRight: pointsRight)
                .frame(height: 14)
            caption
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .transition(.opacity)
    }

    /// The avatars' glow: the one lane's colour, or white when square or owing both ways.
    private var glow: Color {
        lanes.count == 1 ? lanes[0].color : .white
    }

    private var accessibilityText: Text {
        let name = person.displayName
        guard !lanes.isEmpty else {
            return Text("You and \(name) are all square", comment: "Person page: VoiceOver label of the face-off when nobody owes anybody; their name.")
        }
        return lanes.map { lane in
            lane.direction == .youOwe
                ? Text("You owe \(name) \(lane.amount)", comment: "Person page: VoiceOver label of the face-off when the user owes the person; their name, then the amount.")
                : Text("\(name) owes you \(lane.amount)", comment: "Person page: VoiceOver label of the face-off when the person owes the user; their name, then the amount.")
        }
        .reduce(Text(verbatim: "")) { $0 + $1 + Text(verbatim: ". ") }
    }
}

private extension VerticalAlignment {
    enum AvatarCenter: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions[VerticalAlignment.center]
        }
    }

    static let avatarCenter = VerticalAlignment(AvatarCenter.self)
}
