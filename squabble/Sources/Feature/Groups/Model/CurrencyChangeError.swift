import Foundation

nonisolated enum CurrencyChangeError: Error, Equatable, LocalizedError {
    /// There are payments, so the books close first, and someone still owes something.
    case unsettled
    /// A bill is still being converted, or was just added.
    case converting
    /// A bill's day has no rate for one of the currencies.
    case unconvertible
    /// A bill is still open for everyone to claim their items.
    case claiming
    case archived
    case needsInternet
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unsettled:
            String(localized: "Someone still owes something here. Settle up first, then change the currency.", comment: "Squabble currency change error: there are payments and balances aren't all zero.")
        case .converting:
            String(localized: "A bill is still being converted. Give it a moment and try again.", comment: "Squabble currency change error: a bill is still converting.")
        case .unconvertible:
            String(localized: "One of the bills can't be converted into that currency. Nothing changed.", comment: "Squabble currency change error: no rate for a bill's day.")
        case .claiming:
            String(localized: "A bill is still waiting for people to claim their items. Close it first, then change the currency.", comment: "Squabble currency change error: a bill is still open for claiming.")
        case .archived:
            String(localized: "This squabble is archived, so nothing changes any more.", comment: "Squabble currency change error: archived.")
        case .needsInternet:
            String(localized: "Changing the currency needs an internet connection.", comment: "Squabble currency change error: offline.")
        case .unavailable:
            String(localized: "Couldn't reach Squabble. Try again in a moment.", comment: "Invite error: the server call failed.")
        }
    }
}
