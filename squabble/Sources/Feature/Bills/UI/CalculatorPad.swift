import SwiftUI

/// The bill form's own keypad in place of the system one: a row of operators over the digits,
/// so a total can be worked out as it's typed ("12×44").
struct CalculatorPad: View {
    /// Off for amounts with no decimals, like forints or shares.
    let showsSeparator: Bool
    /// With no sum to work out, the = key closes the pad and says so: on pages whose big
    /// button moves on, so closing the pad has a key of its own.
    var closesWithEquals = false
    var hasPendingSum = false
    let onKey: (AmountExpression.Key) -> Void

    @State private var presses = 0

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(AmountExpression.Operator.allCases, id: \.self) { operation in
                    operatorKey(Text(verbatim: String(operation.rawValue)), label: operation.label, key: .operation(operation))
                }
                if closesWithEquals, !hasPendingSum {
                    operatorKey(Text(Image(systemName: "keyboard.chevron.compact.down")), label: Text("Hide keyboard", comment: "Calculator pad: the key that closes the pad, for VoiceOver."), key: .equals)
                } else {
                    operatorKey(Text(verbatim: "="), label: Text("Equals", comment: "Calculator pad: the = key, for VoiceOver."), key: .equals)
                }
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(0..<3) { row in
                    GridRow {
                        ForEach(1...3, id: \.self) { column in
                            let digit = row * 3 + column
                            key(.digit(digit)) { Text(verbatim: "\(digit)") }
                        }
                    }
                }
                GridRow {
                    if showsSeparator {
                        key(.separator) { Text(verbatim: Locale.current.decimalSeparator ?? ".") }
                            .accessibilityLabel(Text("Decimal separator", comment: "Calculator pad: the decimal separator key, for VoiceOver."))
                    } else {
                        Color.clear.frame(height: Self.keyHeight)
                    }
                    key(.digit(0)) { Text(verbatim: "0") }
                    key(.delete) { Image(systemName: "delete.left") }
                        .accessibilityLabel(Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent."))
                }
            }
        }
        .padding(.horizontal, 8)
        .foregroundStyle(.white)
        .sensoryFeedback(.selection, trigger: presses)
    }

    private func operatorKey(_ title: Text, label: Text, key: AmountExpression.Key) -> some View {
        Button {
            press(key)
        } label: {
            title
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel(label)
    }

    private func key(_ key: AmountExpression.Key, @ViewBuilder label: () -> some View) -> some View {
        Button {
            press(key)
        } label: {
            label()
                .font(.system(size: 30, weight: .medium, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: Self.keyHeight)
                .contentShape(.rect)
        }
        .buttonStyle(PadKeyStyle())
    }

    private func press(_ key: AmountExpression.Key) {
        presses += 1
        onKey(key)
    }

    private static let keyHeight: CGFloat = 56
}

private struct PadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                Capsule()
                    .fill(.white.opacity(configuration.isPressed ? 0.12 : 0))
                    .padding(.horizontal, 12)
            }
    }
}

private extension AmountExpression.Operator {
    var label: Text {
        switch self {
        case .plus: Text("Plus", comment: "Calculator pad: the + key, for VoiceOver.")
        case .minus: Text("Minus", comment: "Calculator pad: the − key, for VoiceOver.")
        case .times: Text("Times", comment: "Calculator pad: the × key, for VoiceOver.")
        case .dividedBy: Text("Divided by", comment: "Calculator pad: the ÷ key, for VoiceOver.")
        }
    }
}
