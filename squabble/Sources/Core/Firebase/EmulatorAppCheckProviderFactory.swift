#if DEBUG
import FirebaseAppCheck
import FirebaseCore
import Foundation

/// The emulator ignores App Check, but with the SDK linked and no factory set, Firebase falls
/// back to DeviceCheck and asks Google for tokens with the emulator's made-up key, logging a
/// failure on every request. This hands out a local placeholder instead.
nonisolated final class EmulatorAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
        EmulatorAppCheckProvider()
    }
}

private nonisolated final class EmulatorAppCheckProvider: NSObject, AppCheckProvider {
    func getToken(completion handler: @escaping @Sendable (AppCheckToken?, (any Error)?) -> Void) {
        handler(AppCheckToken(token: "emulator", expirationDate: .distantFuture), nil)
    }
}
#endif
