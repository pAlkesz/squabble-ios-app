#if DEBUG
import FirebaseAuth
import Foundation

/// The fake people `emulator/seed.mjs` puts in the local emulator.
nonisolated enum EmulatorPerson: String, CaseIterable, Identifiable {
    case emma, anna, bela, cili, dora, nori, sanyi, olga, pisti

    var id: String { rawValue }

    /// Local emulator only; opens nothing anywhere else.
    private static let password = "squabble-local"

    func signIn() async throws {
        _ = try await Auth.auth().signIn(withEmail: "\(rawValue)@example.com", password: Self.password)
    }

    /// A fresh account without a profile, for onboarding.
    static func signInAsSomeoneNew() async throws {
        _ = try await Auth.auth().createUser(withEmail: "\(UUID().uuidString)@example.com", password: password)
    }
}
#endif
