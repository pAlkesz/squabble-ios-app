import SwiftUI

/// Pops a squabble's pages (the chat, its info page, its transactions) off home's stack, for a
/// squabble the user has just left or deleted: going back one page would land on a squabble
/// that's gone. Whatever it was opened from, home or the full list, stays. Home provides it.
struct CloseSquabbleAction {
    let close: (_ groupID: String) -> Void

    func callAsFunction(_ groupID: String) {
        close(groupID)
    }
}

extension EnvironmentValues {
    @Entry var closeSquabble = CloseSquabbleAction { _ in }
}
