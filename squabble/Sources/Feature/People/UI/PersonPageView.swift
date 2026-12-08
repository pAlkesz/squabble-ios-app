import SwiftUI

/// A person's page, pushed from the People tab (docs/specs/people.md, "A person's page"): who
/// they are, where the user stands with them across every open squabble they share, and those
/// squabbles with the amount in each, each pushing its squabble. The backdrop glows in the
/// mood of the total with them. Settling up, reminders, history and the rest of the spec's page
/// aren't built yet.
struct PersonPageView: View {
    let personID: String

    @Environment(PeopleStore.self) private var people
    @Environment(GroupsStore.self) private var groups
    @Environment(RatesStore.self) private var rates
    @Environment(PreferencesStore.self) private var preferences
    @Environment(AuthSession.self) private var session

    var body: some View {
        ZStack {
            if let person = people.person(id: personID) {
                page(person)
            } else if people.hasLoaded {
                gone
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationBarTitleDisplayMode(.inline)
        .background {
            CornerGlowBackdrop(palette: mood.palette)
                .animation(.smooth(duration: 1.2), value: mood)
        }
    }

    private func page(_ person: Person) -> some View {
        ScrollView {
            VStack(spacing: 28) {
                header(person)
                standingLine(person)
                sharedSquabbles(person)
                if let standing, standing.shares.contains(where: { $0.amount.minorUnits != 0 }) {
                    PlanFootnote()
                }
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private func header(_ person: Person) -> some View {
        VStack(spacing: 6) {
            AvatarView(person.avatar, size: 96)
                .padding(.bottom, 8)
            Text(verbatim: person.displayName)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
            if let handle = person.handle {
                Text(verbatim: handle.description)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func standingLine(_ person: Person) -> some View {
        let name = person.displayName
        VStack(spacing: 4) {
            switch standing?.direction ?? .square {
            case .owesYou:
                Text("\(name) owes you", comment: "Person page: above the total the person owes the user; their name.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                amount
            case .youOwe:
                Text("You owe \(name)", comment: "Person page: above the total the user owes the person; their name.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                amount
            case .square:
                Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing.")
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text("Nobody owes anybody. Suspicious, but nice.", comment: "Person page: under All square when the user and the person are even.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var amount: some View {
        if let standing {
            Text(verbatim: standing.total.magnitudeText)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
    }

    private func sharedSquabbles(_ person: Person) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SquabbleSectionHeader(Text("Squabbles together", comment: "Person page: header over the open squabbles the user shares with the person."))
            VStack(spacing: 0) {
                let shares = standing?.shares ?? []
                if shares.isEmpty {
                    Text("No open squabbles together right now. The peace won’t last.", comment: "Person page: when the user shares no open squabble with the person.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                } else {
                    ForEach(shares) { share in
                        if let group = groups.group(id: share.groupID) {
                            NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                                shareRow(group: group, amount: share.amount)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func shareRow(group: SquabbleGroup, amount: Money) -> some View {
        let mood = BalanceMood(balances: [amount], rates: rates.rates)
        let magnitude = Text(verbatim: Money(minorUnits: abs(amount.minorUnits), currencyCode: amount.currencyCode).formatted())
            .fontWeight(.semibold)
            .foregroundStyle(mood.palette.top)
        return HStack(spacing: 14) {
            SquabbleImageView(group.image, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: group.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Group {
                    if amount.minorUnits > 0 {
                        Text("Owes you \(magnitude)", comment: "Person page: in this squabble, the person owes the user; the amount.")
                    } else if amount.minorUnits < 0 {
                        Text("You owe \(magnitude)", comment: "The user's balance in a squabble: what they owe altogether.")
                    } else {
                        Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing.")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            if amount.minorUnits != 0 {
                BalanceRowTint(mood: mood)
            }
        }
        .contentShape(.rect)
    }

    private var gone: some View {
        SquabblePlaceholder(
            systemImage: "person.fill.questionmark",
            title: Text("They’re gone", comment: "Person page: title when the person is no longer on the user's People list."),
            message: Text("This person has left the building. Probably to avoid paying.", comment: "Person page: message when the person is no longer on the user's People list.")
        )
    }

    private var standing: PersonStanding? {
        guard let uid = session.user?.id else { return nil }
        return PersonStanding.standings(
            groups: groups.groups,
            uid: uid,
            homeCurrencyCode: preferences.homeCurrencyCode,
            rates: rates.rates
        )[personID]
    }

    private var mood: BalanceMood {
        standing?.total.mood(rates: rates.rates) ?? BalanceMood(balances: [], rates: rates.rates)
    }
}
