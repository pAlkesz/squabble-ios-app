import SwiftUI

/// The People tab (docs/specs/people.md, "The People screen"): everyone the user has squabbled
/// with, sorted by money. Who owes the user and whom the user owes, each with its total in the
/// home currency, then everyone square by how recently they last shared a squabble. Each row
/// pushes the person's page. The amounts are the settle-up plans', which a line under the list
/// says. Costs no reads of its own: the balances come from the squabbles home already listens to.
struct PeopleView: View {
    @Environment(PeopleStore.self) private var people
    @Environment(GroupsStore.self) private var groups
    @Environment(RatesStore.self) private var rates
    @Environment(PreferencesStore.self) private var preferences
    @Environment(AuthSession.self) private var session

    var body: some View {
        // Filling the page either way: a scroll view around the placeholder would size it to
        // its content, not the screen.
        ZStack {
            if people.hasLoaded, people.people.isEmpty {
                empty
                    .transition(.opacity)
            } else if people.hasLoaded {
                list
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.snappy, value: people.people.isEmpty)
        .navigationTitle(Text("People", comment: "People: the tab and the page listing everyone the user has squabbled with."))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var list: some View {
        let sections = sections
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                section(
                    sections.owesYou,
                    title: Text("Owes you", comment: "People: header over the people who owe the user."),
                    total: sections.owedTotal
                )
                section(
                    sections.youOwe,
                    title: Text("You owe", comment: "People: header over the people the user owes."),
                    total: sections.owingTotal
                )
                section(
                    sections.square,
                    title: Text("All square", comment: "People: section and status for people the user owes nothing and who owe the user nothing."),
                    total: nil
                )
                if !sections.owesYou.isEmpty || !sections.youOwe.isEmpty {
                    PlanFootnote()
                }
            }
            .animation(SquabbleRow.reorder, value: sections.owesYou.map(\.id) + sections.youOwe.map(\.id) + sections.square.map(\.id))
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    @ViewBuilder
    private func section(_ entries: [PeopleSections.Entry], title: Text, total: HomeTotal?) -> some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    SquabbleSectionHeader(title)
                    Spacer()
                    if let total {
                        Text(verbatim: total.magnitudeText)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 16)
                    }
                }
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        NavigationLink(value: HomeRoute.person(id: entry.id)) {
                            PersonRow(person: entry.person, standing: entry.standing)
                        }
                        .buttonStyle(.plain)
                        .transition(SquabbleRow.arrival)
                    }
                }
                .padding(.vertical, 8)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            }
        }
    }

    private var empty: some View {
        SquabblePlaceholder(
            systemImage: "person.2",
            title: Text("No people yet", comment: "People: title when the user hasn't squabbled with anyone."),
            message: Text("Share a squabble with someone and they'll turn up here. Friendship, but with receipts.", comment: "People: message when the user hasn't squabbled with anyone.")
        )
    }

    private var sections: PeopleSections {
        PeopleSections(
            people: people.people.filter { $0.id != session.user?.id },
            standings: PersonStanding.standings(
                groups: groups.groups,
                uid: session.user?.id ?? "",
                homeCurrencyCode: preferences.homeCurrencyCode,
                rates: rates.rates
            ),
            homeCurrencyCode: preferences.homeCurrencyCode,
            rates: rates.rates
        )
    }
}
