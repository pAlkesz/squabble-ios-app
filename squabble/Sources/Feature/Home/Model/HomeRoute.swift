/// Everything pushed on home's navigation stack: the squabble list, a squabble, its info page
/// and all its transactions, or the account and its pages.
enum HomeRoute: Hashable {
    case squabbles
    case squabble(id: String)
    case squabbleInfo(id: String)
    case squabbleTransactions(id: String)
    case squabbleMembers(id: String)
    /// An invitation to the squabble with this id, before joining.
    case invitation(id: String)
    case account(AccountPage)

    /// The squabble a page belongs to, if any.
    var groupID: String? {
        switch self {
        case .squabble(let id), .squabbleInfo(let id), .squabbleTransactions(let id), .squabbleMembers(let id): id
        // Not one the user can read yet, so leaving a squabble never closes it.
        case .squabbles, .invitation, .account: nil
        }
    }
}
