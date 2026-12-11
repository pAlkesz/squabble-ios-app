import SwiftUI

/// The person page's verdict on how they pay up (`PaymentHabit`), as a glass pill under their
/// avatar: petty, never mean. Wraps onto two lines rather than widen.
struct PaymentHabitBadge: View {
    let habit: PaymentHabit

    var body: some View {
        // Not a `Label`, which keeps its icon on the first line once the title wraps.
        HStack(spacing: 6) {
            Image(systemName: symbol)
            title
        }
        .font(.caption.weight(.semibold))
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        .accessibilityLabel(Text("Payment habit: \(title)", comment: "Person page: VoiceOver label of the status pill; the label itself."))
    }

    private var title: Text {
        switch habit {
        case .paysBeforeAsked:
            Text("Pays before you ask", comment: "Person page: status for someone who pays the user back without being reminded.")
        case .fashionablyLate:
            Text("Fashionably late", comment: "Person page: status for someone who pays the user back after a reminder or two.")
        case .chronic:
            Text("Chronic “I’ll get you next time”", comment: "Person page: status for someone who needs many reminders, or still owes after the pettiest one.")
        }
    }

    private var symbol: String {
        switch habit {
        case .paysBeforeAsked: "bolt.fill"
        case .fashionablyLate: "clock.fill"
        case .chronic: "tortoise.fill"
        }
    }
}
