import SwiftUI

/// What the calculator pad has typed, as a calculator shows it: a plain number, or the sum
/// dimmed with its result after it ("12×44=528"), and a blinking caret while it has the pad.
/// The caret follows the last key typed, so in a sum it sits before the "=".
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
            if expression.isEmpty {
                Text(verbatim: prefix).foregroundStyle(.white.opacity(0.4))
                Text(verbatim: placeholder)
                    .foregroundStyle(.white.opacity(0.4))
                    .overlay(alignment: .leading) { caret(offset: -Self.caretGap) }
                Text(verbatim: suffix).foregroundStyle(.white.opacity(0.4))
            } else {
                Text(verbatim: prefix)
                Text(verbatim: expression.display())
                    .foregroundStyle(.white.opacity(expression.hasOperator ? 0.5 : 1))
                    .overlay(alignment: .trailing) { caret(offset: Self.caretGap) }
                if expression.hasOperator {
                    Text(verbatim: "=")
                        .foregroundStyle(.white.opacity(0.5))
                        // Room for the caret before it.
                        .padding(.leading, isActive ? 4 : 0)
                    Text(verbatim: expression.result() ?? "…")
                }
                Text(verbatim: suffix)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityText))
    }

    /// Laid over the text rather than beside it, so it takes no room and the number doesn't
    /// shift when it comes and goes.
    @ViewBuilder
    private func caret(offset: CGFloat) -> some View {
        if isActive {
            Caret().offset(x: offset)
        }
    }

    private static let caretGap: CGFloat = 2.5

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
