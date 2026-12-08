import SwiftUI

/// The person page's verdict on how they pay up (`PaymentHabit`), as a glass pill under their
/// name: petty, never mean.
struct PaymentHabitBadge: View {
    let habit: PaymentHabit

    var body: some View {
        Label {
            title
        } icon: {
            Image(systemName: symbol)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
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
