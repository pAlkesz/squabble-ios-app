import SwiftUI

/// One line of a person's History: a payment either way or a nudge either way, coloured by what
/// it is — green for money coming in, amber for money going out, yellow for a nudge — on the
/// squabble's picture, with the amount signed or the nudge's pettiness as flames.
struct PersonHistoryRow: View {
    let entry: PersonHistory.Entry
    let person: Person
    /// Nil once the squabble is gone from the user's list.
    let group: SquabbleGroup?

    var body: some View {
        HStack(spacing: 14) {
            picture
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(verbatim: subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .foregroundStyle(.white)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            LinearGradient(
                stops: [
                    .init(color: color.opacity(0.22), location: 0),
                    .init(color: color.opacity(0), location: 0.6),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .clipShape(BalanceRowTint.Outline())
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var picture: some View {
        Group {
            if let group {
                SquabbleImageView(group.image, size: 44)
            } else {
                Circle().fill(.white.opacity(0.1)).frame(width: 44, height: 44)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.black.opacity(0.8))
                .frame(width: 20, height: 20)
                .background(color, in: .circle)
                .overlay(Circle().strokeBorder(Color.backdropDeep, lineWidth: 2))
                .offset(x: 4, y: 4)
        }
        .accessibilityHidden(true)
    }

    private var title: Text {
        let name = person.displayName
        switch kind {
        case .paidThem:
            return Text("You paid \(name)", comment: "Person page, History: the user paid the person; their name. The amount shows beside it.")
        case .paidYou:
            return Text("\(name) paid you", comment: "Person page, History: the person paid the user; their name. The amount shows beside it.")
        case .nudgedThem:
            return Text("You nudged \(name)", comment: "Person page, History: the user reminded the person to pay; their name.")
        case .nudgedYou:
            return Text("\(name) nudged you", comment: "Person page, History: the person reminded the user to pay; their name.")
        }
    }

    private var subtitle: String {
        switch entry {
        case .payment(let payment):
            return [group?.name, BillText.day(payment.settlement.date)].compactMap(\.self).joined(separator: " · ")
        case .nudge(let nudge):
            let when = BillText.day(CalendarDay(nudge.reminder.createdAt ?? .now))
            return [nudge.reminder.amount.formatted(), group?.name, when].compactMap(\.self).joined(separator: " · ")
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch entry {
        case .payment(let payment):
            let sign = kind == .paidYou ? "+" : "−"
            Text(verbatim: sign + payment.settlement.amount.formatted())
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .fixedSize()
        case .nudge(let nudge):
            // One flame per step up the pettiness ladder.
            HStack(spacing: 1) {
                ForEach(0...min(nudge.reminder.level, Reminder.maxLevel), id: \.self) { _ in
                    Image(systemName: "flame.fill")
                }
            }
            .font(.caption)
            .foregroundStyle(color)
            .accessibilityLabel(Text("Pettiness \(nudge.reminder.level + 1) of \(Reminder.maxLevel + 1)", comment: "Person page, History: VoiceOver label of a nudge's flames; how petty it was, then the most it can be."))
        }
    }

    private enum Kind {
        case paidThem, paidYou, nudgedThem, nudgedYou
    }

    private var kind: Kind {
        switch entry {
        case .payment(let payment):
            payment.settlement.to == person.id ? .paidThem : .paidYou
        case .nudge(let nudge):
            nudge.reminder.to == person.id ? .nudgedThem : .nudgedYou
        }
    }

    private var symbol: String {
        switch kind {
        case .paidThem: "arrow.up.right"
        case .paidYou: "arrow.down.left"
        case .nudgedThem, .nudgedYou: "bell.fill"
        }
    }

    private var color: Color {
        switch kind {
        case .paidYou: .backdropTop
        case .paidThem: .balanceAmberTop
        case .nudgedThem, .nudgedYou: .nudge
        }
    }
}
