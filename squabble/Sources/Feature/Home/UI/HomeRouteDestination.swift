import SwiftUI

/// The page for a route on any tab's stack, with its backdrop. Pushed pages carry their own
/// backdrop, as onboarding's pages do: a shared one behind the stack would show both pages'
/// content overlapping mid-push. A squabble's pages hide the tab bar, as a chat does, so the
/// composer has the bottom of the screen to itself.
struct HomeRouteDestination: View {
    let route: HomeRoute

    var body: some View {
        page
            .containerBackground(.clear, for: .navigation)
            .toolbarVisibility(route.groupID == nil ? .automatic : .hidden, for: .tabBar)
    }

    @ViewBuilder
    private var page: some View {
        switch route {
        case .squabble(let id):
            // Paints its own backdrop, tinted by the squabble's balance.
            SquabbleView(groupID: id)
        case .squabbleInfo(let id):
            SquabbleInfoView(groupID: id)
                .background { SquabbleMoodBackdrop(groupID: id, isDimmed: true) }
        case .squabbleTransactions(let id):
            SquabbleTransactionsView(groupID: id)
                .background { SquabbleMoodBackdrop(groupID: id, isDimmed: true) }
        case .squabbleMembers(let id):
            SquabbleMembersView(groupID: id)
                .background { SquabbleMoodBackdrop(groupID: id, isDimmed: true) }
        case .invitations:
            SquabbleInvitationsView()
                .background { QuietBackdrop(tone: .invitations) }
        case .invitation(let id):
            // The squabble itself, read-only until answered.
            SquabbleView(groupID: id, isInvitation: true)
        case .person(let id):
            // Paints its own backdrop, tinted by where the user stands with them.
            PersonPageView(personID: id)
        case .account(.archivedSquabbles):
            // A list of squabbles, like the full list's slate rather than the account's
            // green, which would blur into the owed rows; dimmer, as nothing goes on there.
            ArchivedSquabblesView()
                .background { QuietBackdrop(tone: .archived) }
        case .account(let page):
            accountPage(page)
                .background { ProfileBackdrop() }
        }
    }

    @ViewBuilder
    private func accountPage(_ page: AccountPage) -> some View {
        switch page {
        case .account: AccountView()
        case .displayName: DisplayNameEditView()
        case .paymentDetails: PaymentDetailsView()
        case .homeCurrency: HomeCurrencyPicker()
        case .archivedSquabbles: ArchivedSquabblesView()
        }
    }
}
