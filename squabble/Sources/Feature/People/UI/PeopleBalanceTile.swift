import SwiftUI

/// One side of the People strip as a square tile, after Revolut's analytics cards: what's owed
/// that way, a bar cut into each person's share of it, and the biggest few by name. Their
/// avatars are the bar's legend: a persona's disc is the colour of its slice, a photo wears it as
/// a ring. Three rows at most: past three people, all but the biggest two share one grey slice and
/// a row of their stacked faces saying how many, so neither the bar nor the tile runs away.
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

    private static let rows = 3
    private static let maxRestAvatars = 2
    private static let avatarSize: CGFloat = 20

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

    /// Everyone by name when they fit; otherwise the last row stands for everyone else.
    private var namedCount: Int { entries.count <= Self.rows ? entries.count : Self.rows - 1 }
    private var named: ArraySlice<PeopleList.Entry> { entries.prefix(namedCount) }
    private var rest: ArraySlice<PeopleList.Entry> { entries.dropFirst(namedCount) }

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

    /// Names on the left, cut short when long; amounts right-aligned, never cut.
    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(named) { entry in
                row(Text(verbatim: firstName(entry.person)), amount: entry.standing?.total.magnitudeText ?? "") {
                    legendAvatar(entry)
                }
            }
            if !rest.isEmpty {
                row(
                    // Shrinks a little before it's cut: beside two faces it's tight.
                    Text("+\(rest.count) more", comment: "People: on a tile of the strip, beside the faces of everyone past the biggest two, how many they are; their amount together on the right.")
                        .minimumScaleFactor(0.75),
                    amount: restTotal.magnitudeText
                ) {
                    restAvatars
                }
            }
        }
    }

    private func row(_ name: some View, amount: String, @ViewBuilder leading: () -> some View) -> some View {
        HStack(spacing: 6) {
            leading()
            // Taking the room itself rather than leaving it to a spacer, whose own gaps would
            // cost "+2 more" its last letters.
            name
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: amount)
                .monospacedDigit()
                .lineLimit(1)
                .layoutPriority(1)
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.85))
    }

    private func legendAvatar(_ entry: PeopleList.Entry) -> some View {
        AvatarView(entry.person.avatar, size: Self.avatarSize)
            .overlay {
                if case .photo = entry.person.avatar {
                    Circle().strokeBorder(segmentColor(of: entry), lineWidth: 2)
                }
            }
    }

    /// The first two of the others' faces overlapping, as on a bill in the chat; the text beside
    /// them says how many there are.
    private var restAvatars: some View {
        HStack(spacing: -9) {
            ForEach(rest.prefix(Self.maxRestAvatars)) { entry in
                AvatarView(entry.person.avatar, size: Self.avatarSize)
            }
        }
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
