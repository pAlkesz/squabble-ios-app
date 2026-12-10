import SwiftUI
import UIKit

/// A tab root's filter button: a menu of All and each `BalanceFilter`, each with its icon, the
/// one in force ticked. While a filter is on the button shows that filter's icon, in the colour
/// the rows give that side of the money, so a narrowed list never passes for the whole one.
/// Choices with nothing to show are disabled.
struct BalanceFilterMenu: View {
    @Binding var filter: BalanceFilter?
    /// The filters that would show something.
    let available: Set<BalanceFilter>

    var body: some View {
        Menu {
            // Toggles: a menu ticks the one that's on, and greys out a disabled one.
            option(for: nil)
            Section {
                ForEach(BalanceFilter.allCases, id: \.self) { choice in
                    option(for: choice)
                        .disabled(!available.contains(choice))
                }
            }
        } label: {
            // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
            Image(systemName: Self.icon(of: filter))
                .foregroundStyle(Self.color(of: filter))
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(Text("Filter", comment: "Filter menu: VoiceOver label of the button that narrows the list by balance."))
        .accessibilityValue(title(of: filter))
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func option(for choice: BalanceFilter?) -> some View {
        Toggle(isOn: Binding(
            get: { filter == choice },
            set: { isOn in
                guard isOn else { return }
                withAnimation(.snappy) { filter = choice }
            }
        )) {
            Label {
                title(of: choice)
            } icon: {
                menuIcon(for: choice)
            }
        }
    }

    /// A menu draws its icons as templates in its own colour, whatever the SwiftUI style says;
    /// only an image tinted beforehand keeps its colour there.
    private func menuIcon(for choice: BalanceFilter?) -> Image {
        let name = Self.icon(of: choice)
        guard let symbol = UIImage(systemName: name) else { return Image(systemName: name) }
        return Image(uiImage: symbol.withTintColor(UIColor(Self.color(of: choice)), renderingMode: .alwaysOriginal))
    }

    private func title(of filter: BalanceFilter?) -> Text {
        switch filter {
        case nil: Text("All", comment: "Filter menu: shows everything, no filter.")
        case .unsettled: Text("Unsettled", comment: "Filter menu: only what has money owed either way.")
        case .youOwe: Text("You owe", comment: "People: header over the people the user owes.")
        case .owedToYou: Text("Owed to you", comment: "People: the strip's side with what everyone owes the user; tapping it shows only them.")
        }
    }

    /// Which way the money goes: out of the user's pocket, into it, or either.
    private static func icon(of filter: BalanceFilter?) -> String {
        switch filter {
        case nil: "line.3.horizontal.decrease"
        case .unsettled: "arrow.left.arrow.right"
        case .youOwe: "arrow.up.forward"
        case .owedToYou: "arrow.down.backward"
        }
    }

    /// The rows' colours for each side; either side is a pending yellow, not the petrol that
    /// means all square.
    private static func color(of filter: BalanceFilter?) -> Color {
        switch filter {
        case nil: .white
        case .unsettled: .onboardingAmber
        case .youOwe: .balanceRedTop
        case .owedToYou: .backdropTop
        }
    }
}
