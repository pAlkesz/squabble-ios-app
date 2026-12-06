/// The account screens, pushed on home's navigation stack: the account itself, then its
/// editing pages and the archived squabbles.
enum AccountPage: Hashable {
    case account
    case displayName
    case paymentDetails
    case homeCurrency
    case archivedSquabbles
}
