import SwiftUI

/// A tab root's filter button: a menu of All and each `BalanceFilter`, the one in force ticked.
/// Its icon fills while a filter is on, so a narrowed list never passes for the whole one.
/// Choices with nothing to show are disabled.
struct BalanceFilterMenu: View {
    @Binding var filter: BalanceFilter?
    /// The filters that would show something.
    let available: Set<BalanceFilter>

    var body: some View {
        Menu {
            // Toggles: a menu ticks the one that's on, and greys out a disabled one.
            option(Text("All", comment: "Filter menu: shows everything, no filter."), for: nil)
            Section {
                ForEach(BalanceFilter.allCases, id: \.self) { choice in
                    option(title(of: choice), for: choice)
                        .disabled(!available.contains(choice))
                }
            }
        } label: {
            // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
            Image(systemName: filter == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                .foregroundStyle(.white)
        }
        .accessibilityLabel(Text("Filter", comment: "Filter menu: VoiceOver label of the button that narrows the list by balance."))
        .accessibilityValue(filter.map(title(of:)) ?? Text("All", comment: "Filter menu: shows everything, no filter."))
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func option(_ title: Text, for choice: BalanceFilter?) -> some View {
        Toggle(isOn: Binding(
            get: { filter == choice },
            set: { isOn in
                guard isOn else { return }
                withAnimation(.snappy) { filter = choice }
            }
        )) {
            title
        }
    }

    private func title(of filter: BalanceFilter) -> Text {
        switch filter {
        case .unsettled: Text("Unsettled", comment: "Filter menu: only what has money owed either way.")
        case .youOwe: Text("You owe", comment: "People: header over the people the user owes.")
        case .owedToYou: Text("Owed to you", comment: "People: the strip's side with what everyone owes the user; tapping it shows only them.")
        }
    }
}
