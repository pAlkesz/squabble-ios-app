import SwiftUI

/// Pushed from the new-squabble screen and the bill form: every common currency, or just
/// those `allowed`, searchable. Choosing one pops back, unless `onPick` takes over (the info
/// page asks before switching).
struct SquabbleCurrencyPicker: View {
    @Binding var selection: String
    var allowed: Set<String>?
    var onPick: ((String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    /// Built once: ~150 localized names are too much to redo on every view update.
    private static let options = CurrencyOption.all()

    var body: some View {
        List {
            ForEach(Self.options.filter { (allowed?.contains($0.code) ?? true) && $0.matches(query) }) { option in
                CurrencyRow(
                    flag: option,
                    title: Text(verbatim: option.name),
                    detail: CurrencyRow.detail(for: option),
                    isSelected: option.code == selection
                ) {
                    if let onPick {
                        onPick(option.code)
                    } else {
                        selection = option.code
                        dismiss()
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        // Same as the home currency picker: cancelling the search animates the list's
        // update inside UIKit's cancel animation unless its updates never animate.
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle(Text("Currency"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
