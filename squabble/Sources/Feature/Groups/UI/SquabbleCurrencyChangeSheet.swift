import SwiftUI

/// The currency tile's sheet on a squabble's info page: the currencies with rates, and a prompt
/// over the list before switching, so cancelling it leaves the list open for another pick.
/// Only a confirmed switch closes the sheet and hands the code to `onConfirm`.
struct SquabbleCurrencyChangeSheet: View {
    let group: SquabbleGroup
    let allowed: Set<String>
    /// Payments outside a closed chapter: switching then closes the books, and needs everyone
    /// settled first.
    let hasPayments: Bool
    let onConfirm: (_ code: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection = ""
    @State private var prompt: Prompt?

    private enum Prompt: Equatable {
        case confirm(String)
        case unsettled
    }

    var body: some View {
        NavigationStack {
            SquabbleCurrencyPicker(selection: $selection, allowed: allowed, onPick: pick)
                .background { Color.backdropDeep.ignoresSafeArea() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .presentationBackground(Color.backdropDeep)
        .tint(.white)
        .onAppear { selection = group.currencyCode }
        .alert(
            title,
            isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }),
            presenting: prompt
        ) { prompt in
            switch prompt {
            case .confirm(let code):
                Button(role: .cancel) {} label: {
                    Text("Never mind", comment: "Squabble settings: cancel button in a confirmation prompt.")
                }
                Button(role: .destructive) {
                    onConfirm(code)
                    dismiss()
                } label: {
                    Text("Switch", comment: "Currency change prompt: the button that changes the squabble's currency.")
                }
            case .unsettled:
                Button("OK", role: .cancel) {}
            }
        } message: { prompt in
            Text(verbatim: message(for: prompt))
        }
    }

    private func pick(_ code: String) {
        guard code != group.currencyCode else {
            dismiss()
            return
        }
        prompt = hasPayments && !group.isEveryoneSettled ? .unsettled : .confirm(code)
    }

    private var title: Text {
        switch prompt {
        case .confirm(let code):
            Text("Switch to \(CurrencyOption(code: code).name)?", comment: "Currency change prompt: title; the new currency's full name ('Hungarian Forint').")
        case .unsettled, nil:
            Text("Not so fast", comment: "Squabble settings: alert title when leaving or changing currency is blocked by unsettled money.")
        }
    }

    private func message(for prompt: Prompt) -> String {
        switch prompt {
        case .unsettled:
            return CurrencyChangeError.unsettled.localizedDescription
        case .confirm(let code):
            if hasPayments {
                return String(
                    localized: "Everyone's settled, so the books close: bills and payments so far stay in \(group.currencyCode) as history, and the squabble starts again at zero in \(code).",
                    comment: "Currency change prompt when there are payments: the old currency's code, then the new one's."
                )
            }
            return String(localized: "Every bill is converted again at the rate of its own day. Switching back gives the same numbers.", comment: "Currency change prompt when there are no payments.")
        }
    }
}
