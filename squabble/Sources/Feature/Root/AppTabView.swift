import SwiftUI

/// The signed-in app: a tab bar of Home, Squabbles and People, each with its own navigation stack
/// (docs/specs/home.md, "Tabs"). Owns the stores every tab shares, kept live while signed in,
/// and the actions pushed pages use to move around their tab's stack.
struct AppTabView: View {
    @Environment(AuthSession.self) private var session
    @Environment(InviteInbox.self) private var inviteInbox
    @Environment(\.isMembershipWelcomeShowing) private var isWelcomeShowing
    @State private var preferences = PreferencesStore()
    @State private var groups = GroupsStore()
    @State private var people = PeopleStore()
    @State private var rates = RatesStore()
    @State private var newSquabble = NewSquabbleHandoff()
    @State private var selection = AppTab.home
    @State private var paths: [AppTab: [HomeRoute]] = [:]
    #if DEBUG
    @State private var debugBalances = DebugBalances()
    #endif

    var body: some View {
        tabs
            .task(id: session.user?.id) {
                guard let uid = session.user?.id else { return }
                async let preferences: Void = preferences.observe(uid: uid)
                async let groups: Void = groups.observe(uid: uid)
                async let people: Void = people.observe(uid: uid)
                async let rates: Void = rates.observe()
                _ = await (preferences, groups, people, rates)
            }
            .onChange(of: session.profile, initial: true) { _, profile in
                groups.profile = profile
            }
            // Signing out happens from the Membership page; the next sign-in should land on
            // home, not back where the last one left off.
            .onChange(of: session.user == nil) { _, isSignedOut in
                guard isSignedOut else { return }
                paths.removeAll()
                selection = .home
            }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            Tab(value: AppTab.home) {
                stack(for: .home) {
                    HomeView(onCreated: openNew)
                }
            } label: {
                Label {
                    Text("Home", comment: "Tab bar: the home tab, with the total and the tiles.")
                } icon: {
                    Image(systemName: "house.fill")
                }
            }

            Tab(value: AppTab.squabbles) {
                stack(for: .squabbles) {
                    SquabbleListView(currencyCode: preferences.homeCurrencyCode, onCreated: openNew)
                        .background { QuietBackdrop() }
                        .containerBackground(.clear, for: .navigation)
                }
            } label: {
                Label {
                    Text("Squabbles", comment: "Home: title of the tile listing the user's squabbles.")
                } icon: {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                }
            }

            Tab(value: AppTab.people) {
                stack(for: .people) {
                    PeopleView()
                        .background { QuietBackdrop(tone: .people) }
                        .containerBackground(.clear, for: .navigation)
                }
            } label: {
                Label {
                    Text("People", comment: "People: the tab and the page listing everyone the user has squabbled with.")
                } icon: {
                    Image(systemName: "person.2.fill")
                }
            }
        }
        // Held back while the membership welcome is up, so a link opened before signing up
        // shows once the new member is home.
        .sheet(item: Binding(
            get: { isWelcomeShowing ? nil : inviteInbox.pending },
            set: { inviteInbox.pending = $0 }
        )) { invite in
            JoinSquabbleSheet(invite: invite) { push(.squabble(id: $0)) }
                .presentationBackground { ProfileBackdrop() }
                .presentationDetents([.medium, .large])
        }
        // The system back button and the selected tab follow the tint.
        .tint(.white)
        .environment(preferences)
        .environment(groups)
        .environment(newSquabble)
        .environment(people)
        .environment(rates)
        #if DEBUG
        .environment(debugBalances)
        #endif
        .environment(\.selectTab, SelectTabAction { selection = $0 })
        .environment(\.showAccountPage, ShowAccountPageAction { push(.account($0)) })
        .environment(\.openSquabble, OpenSquabbleAction { push(.squabble(id: $0)) })
        .environment(\.closeSquabble, CloseSquabbleAction { groupID in
            let path = paths[selection] ?? []
            if let first = path.firstIndex(where: { $0.groupID == groupID }) {
                paths[selection] = Array(path[..<first])
            }
        })
    }

    private func stack(for tab: AppTab, @ViewBuilder root: () -> some View) -> some View {
        NavigationStack(path: path(for: tab)) {
            root()
                .tabBarOnlyAtRoot()
                .navigationDestination(for: HomeRoute.self) { route in
                    HomeRouteDestination(route: route)
                }
        }
    }

    private func path(for tab: AppTab) -> Binding<[HomeRoute]> {
        Binding(
            get: { paths[tab] ?? [] },
            set: { paths[tab] = $0 }
        )
    }

    /// A new squabble opens on the tab it was created from.
    private func openNew(_ id: String) {
        newSquabble.groupID = id
        push(.squabble(id: id))
    }

    /// Onto the current tab, unless it's already the page on top: a quick double tap would
    /// otherwise push the same page twice.
    private func push(_ route: HomeRoute) {
        guard paths[selection]?.last != route else { return }
        paths[selection, default: []].append(route)
    }
}
