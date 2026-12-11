import FirebaseAppCheck
import FirebaseCore

/// Proves calls come from the real app, so only it can spend the cloud receipt reader's budget
/// (docs/specs/receipt-scanning.md). App Attest on release builds; debug builds and the
/// simulator use a debug token, which has to be registered in the Firebase console once: the
/// app prints it to the console on its first call.
nonisolated final class SquabbleAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
        #if DEBUG
        AppCheckDebugProvider(app: app)
        #else
        AppAttestProvider(app: app)
        #endif
    }
}
