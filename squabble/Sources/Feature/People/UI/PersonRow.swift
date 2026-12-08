import SwiftUI

/// Someone on the People screen: avatar, name and handle, and what the settle-up plans have the
/// two of them pay each other, in the home currency, tinted by its mood like a squabble row.
/// Nothing on the right when square.
struct PersonRow: View {
    let person: Person
    let standing: PersonStanding?

    @Environment(RatesStore.self) private var rates

    var body: some View {
        HStack(spacing: 14) {
            AvatarView(person.avatar, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: person.displayName)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                if let handle = person.handle {
                    Text(verbatim: handle.description)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let standing, standing.direction != .square {
                Text(verbatim: standing.total.magnitudeText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(standing.total.mood(rates: rates.rates).palette.top)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            if let standing, standing.direction != .square {
                BalanceRowTint(mood: standing.total.mood(rates: rates.rates))
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: Text {
        guard let standing else { return Text(verbatim: "") }
        let amount = standing.total.magnitudeText
        switch standing.direction {
        case .owesYou:
            return Text("Owes you \(amount)", comment: "People: accessibility value of a person who owes the user; the amount.")
        case .youOwe:
            return Text("You owe \(amount)", comment: "People: accessibility value of a person the user owes; the amount.")
        case .square:
            return Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing.")
        }
    }
}
