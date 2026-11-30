import SwiftUI

/// What the calculator pad has typed, as a calculator shows it: a plain number, or the sum
/// with its result after it once it has one ("12×44=528"), and a blinking caret while it has
/// the pad. The caret follows the last key typed, so in a sum it sits before the "=".
struct CalculatorReadout: View {
    let expression: AmountExpression
    /// Shown dimmed while nothing is typed.
    let placeholder: String
    /// Around the number, like "€" before or " Ft" / "%" after; empty for none.
    var prefix = ""
    var suffix = ""
    let isActive: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: prefix)
            Text(verbatim: expression.isEmpty ? placeholder : expression.display())
                .contentTransition(.numericText())
                .overlay(alignment: .trailing) { caret }
            // Only once there's something to work out: "12+2=14", but just "12+".
            if expression.isCompleteSum {
                Text(verbatim: "=" + (expression.result() ?? "…"))
                    .contentTransition(.numericText())
                    .transition(.opacity.combined(with: .scale(scale: 0.6, anchor: .leading)))
            }
            // "14+" is still on its way to an amount, so it isn't written as one.
            if !isAwaitingNumber {
                Text(verbatim: suffix)
            }
        }
        .foregroundStyle(.white.opacity(expression.isEmpty ? 0.4 : 1))
        .lineLimit(1)
        // Keys roll in and out rather than pop.
        .animation(.snappy(duration: 0.25), value: expression)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityText))
    }

    /// Laid over the text rather than beside it, so it takes no room: the characters keep
    /// their spacing wherever it stands, and nothing shifts when it comes and goes.
    @ViewBuilder
    private var caret: some View {
        if isActive {
            Caret().offset(x: 2.5)
        }
    }

    private var isAwaitingNumber: Bool { expression.hasOperator && !expression.isCompleteSum }

    private var accessibilityText: String {
        prefix + (expression.isEmpty ? placeholder : expression.result() ?? expression.display()) + suffix
    }
}

private struct Caret: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            Capsule()
                .fill(Color.accent)
                .frame(width: 3)
                .padding(.vertical, 4)
                .opacity(Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0 ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}
