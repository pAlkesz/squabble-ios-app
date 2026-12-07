/// Everything pushed on home's navigation stack: the squabble list, a squabble, its info page
/// and all its transactions, or the account and its pages.
enum HomeRoute: Hashable {
    case squabbles
    case squabble(id: String)
    case squabbleInfo(id: String)
    case squabbleTransactions(id: String)
    case squabbleMembers(id: String)
    case account(AccountPage)

    /// The squabble a page belongs to, if any.
    var groupID: String? {
        switch self {
        case .squabble(let id), .squabbleInfo(let id), .squabbleTransactions(let id), .squabbleMembers(let id): id
        case .squabbles, .account: nil
        }
    }
}
