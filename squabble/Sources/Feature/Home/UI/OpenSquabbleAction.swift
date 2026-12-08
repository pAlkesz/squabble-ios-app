import SwiftUI

/// Pushes a squabble onto the current tab's stack from code, for a page that makes one (a
/// person's "Squabble with them") rather than linking to one. The tab view provides it.
struct OpenSquabbleAction {
    let open: (_ groupID: String) -> Void

    func callAsFunction(_ groupID: String) {
        open(groupID)
    }
}

extension EnvironmentValues {
    @Entry var openSquabble = OpenSquabbleAction { _ in }
}
