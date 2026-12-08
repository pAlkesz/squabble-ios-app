import SwiftUI

/// Switches the tab bar to a tab, for links on one tab that lead to another (home's squabbles
/// tile opens the Squabbles tab). The root tab view provides it.
struct SelectTabAction {
    let select: (AppTab) -> Void

    func callAsFunction(_ tab: AppTab) {
        select(tab)
    }
}

extension EnvironmentValues {
    @Entry var selectTab = SelectTabAction { _ in }
}
