import SwiftUI

/// What the calculator pad has typed, as a calculator shows it: a plain number, or the sum
/// dimmed with its result after it ("12×44=528"), and a blinking caret while it has the pad.
struct CalculatorReadout: View {
    let expression: AmountExpression
    /// Shown dimmed while nothing is typed.
    let placeholder: String
    /// After the number, like "%"; nil for none.
    var suffix: String?
    let isActive: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if expression.isEmpty {
                Text(verbatim: placeholder + (suffix ?? ""))
                    .foregroundStyle(.white.opacity(0.4))
            } else {
                if expression.hasOperator {
                    Text(verbatim: expression.display() + "=")
                        .foregroundStyle(.white.opacity(0.5))
                    Text(verbatim: expression.result() ?? "…")
                } else {
                    Text(verbatim: expression.display())
                }
                if let suffix { Text(verbatim: suffix) }
            }
        }
        .lineLimit(1)
        .overlay(alignment: .trailing) {
            if isActive {
                Caret().offset(x: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityText))
    }

    private var accessibilityText: String {
        if expression.isEmpty { return placeholder + (suffix ?? "") }
        return (expression.result() ?? expression.display()) + (suffix ?? "")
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
