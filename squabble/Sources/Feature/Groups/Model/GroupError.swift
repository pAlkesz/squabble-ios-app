import Foundation

nonisolated enum GroupError: LocalizedError, Equatable {
    case invalidName
    case notSignedIn
    case unavailable
    case photoNeedsInternet
    case newPhotoNeedsInternet
    case unsettled
    case notCreator

    var errorDescription: String? {
        switch self {
        case .invalidName:
            String(localized: "Give the squabble a name, 50 characters at most.")
        case .notSignedIn:
            String(localized: "You're not signed in.")
        case .unavailable:
            String(localized: "Squabbles aren't available in this build.")
        case .photoNeedsInternet:
            String(localized: "You're offline, and the photo needs the internet. Remove it to create the squabble now, or try again when you're back.")
        case .newPhotoNeedsInternet:
            String(localized: "You're offline, and the new photo needs the internet. Try again when you're back.", comment: "Edit squabble: saving a new photo offline.")
        case .unsettled:
            String(localized: "Settle up before you go. Nobody walks out on a debt.", comment: "Leaving a squabble: refused while the user's balance isn't zero.")
        case .notCreator:
            String(localized: "Only whoever started the squabble can do that.", comment: "Squabble settings: archive or delete tried by someone who isn't the creator.")
        }
    }
}
