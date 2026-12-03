import SwiftUI

/// Pops home's stack back to home, for a page whose squabble the user has just left or
/// deleted: going back one page would land on a squabble that's gone. Home provides it.
struct PopToHomeAction {
    let pop: () -> Void

    func callAsFunction() {
        pop()
    }
}

extension EnvironmentValues {
    @Entry var popToHome = PopToHomeAction {}
}
