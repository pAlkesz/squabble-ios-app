import SwiftUI

/// One side of the People strip as a square tile, after Revolut's analytics cards: what's owed
/// that way, a bar cut into each person's share of it, and the biggest few by name. Their
/// avatars are the bar's legend: a persona's disc is the colour of its slice, a photo wears it as
/// a ring. Past three people the rest share one grey slice, so the bar never turns to confetti.
/// The whole tile is washed in its side's colour. Tapping it filters the list to those people.
struct PeopleBalanceTile: View {
    let title: Text
    let total: HomeTotal
    /// Biggest first.
    let entries: [PeopleList.Entry]
    /// The side's colour, for the amount: green when they owe the user, red when the user owes.
    let color: Color
    /// A deeper shade of it, for the tile's wash: the bright one greys out over the violet.
    let wash: Color
    let rates: ExchangeRates?
    let isSelected: Bool
    let action: () -> Void

    private static let named = 3

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                title
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text(verbatim: total.magnitudeText)
                    .font(.title2.bold())
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                bar
                    .padding(.top, 12)
                legend
                    .padding(.top, 12)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background { background }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
                        .strokeBorder(.white.opacity(0.6), lineWidth: 1.5)
                }
            }
            .contentShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
    }

    private var named: ArraySlice<PeopleList.Entry> { entries.prefix(Self.named) }
    private var rest: ArraySlice<PeopleList.Entry> { entries.dropFirst(Self.named) }

    /// Each named person's slice of the total, then everyone else's in one.
    private var bar: some View {
        let slices = named.map { (id: $0.id, color: segmentColor(of: $0), weight: weight(of: [$0])) }
            + (rest.isEmpty ? [] : [(id: "rest", color: Color.white.opacity(0.3), weight: weight(of: rest))])
        let sum = max(slices.map(\.weight).reduce(0, +), 1)
        return GeometryReader { proxy in
            let gaps = CGFloat(max(slices.count - 1, 0)) * 2
            HStack(spacing: 2) {
                ForEach(slices, id: \.id) { slice in
                    Capsule()
                        .fill(slice.color)
                        .frame(width: max(4, (proxy.size.width - gaps) * slice.weight / sum))
                }
            }
        }
        .frame(height: 8)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(named) { entry in
                HStack(spacing: 6) {
                    legendAvatar(entry)
                    line(Text(verbatim: "\(firstName(entry.person)) · \(entry.standing?.total.magnitudeText ?? "")"))
                }
            }
            if !rest.isEmpty {
                HStack(spacing: 6) {
                    Circle()
                        .fill(.white.opacity(0.3))
                        .frame(width: 20, height: 20)
                    line(Text("+\(rest.count) more · \(restTotal.magnitudeText)", comment: "People: on a tile of the strip, after the biggest few by name, how many more people there are and what they come to together."))
                }
            }
        }
    }

    private func legendAvatar(_ entry: PeopleList.Entry) -> some View {
        AvatarView(entry.person.avatar, size: 20)
            .overlay {
                if case .photo = entry.person.avatar {
                    Circle().strokeBorder(segmentColor(of: entry), lineWidth: 2)
                }
            }
    }

    private func line(_ text: Text) -> some View {
        text
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private var restTotal: HomeTotal {
        HomeTotal(
            amounts: rest.flatMap { $0.standing?.shares.map(\.amount) ?? [] },
            homeCurrencyCode: total.headline.currencyCode,
            rates: rates
        )
    }

    /// A share of the bar: the amount in the home currency, sign dropped.
    private func weight(of entries: some Sequence<PeopleList.Entry>) -> Double {
        entries.reduce(0) { $0 + Double(abs($1.standing?.total.headline.minorUnits ?? 0)) }
    }

    private var background: some View {
        RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
            .fill(.black.opacity(0.25))
            .overlay {
                LinearGradient(
                    colors: [wash.opacity(isSelected ? 0.6 : 0.45), wash.opacity(isSelected ? 0.35 : 0.2)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .clipShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
            }
    }

    private func segmentColor(of entry: PeopleList.Entry) -> Color {
        switch entry.person.avatar {
        case .preset(let color), .persona(_, let color): color.color
        case .photo: AvatarColor.default(for: entry.person.id).color
        }
    }

    private func firstName(_ person: Person) -> String {
        person.displayName.split(separator: " ").first.map(String.init) ?? person.displayName
    }
}
