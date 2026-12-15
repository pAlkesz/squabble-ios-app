import SwiftUI
import UIKit

extension View {
    /// Shows `pad` as the keyboard while `isActive`: iOS's own input view, so going from a text
    /// field to an amount and back swaps keyboards the way the system's own do, and whatever sits
    /// in a bottom safe-area bar rides on it. A pad in a bar of the page's own was animated apart
    /// from the keyboard, and the bar above them jumped. The pad keeps its own height (matching
    /// the system keyboard's squeezed its keys); the bar moves by the difference, in one go.
    /// `onClose` runs when something else takes over (a text field, a drag that dismisses it),
    /// never when `isActive` turned off.
    func padKeyboard(isActive: Bool, onClose: @escaping () -> Void, @ViewBuilder pad: () -> some View) -> some View {
        background {
            PadKeyboardHost(isActive: isActive, pad: AnyView(pad()), onClose: onClose)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .accessibilityHidden(true)
        }
    }
}

/// A text field nobody sees, there to be first responder with the pad as its input view.
private struct PadKeyboardHost: UIViewRepresentable {
    let isActive: Bool
    let pad: AnyView
    let onClose: () -> Void

    func makeUIView(context: Context) -> PadField {
        PadField()
    }

    func updateUIView(_ field: PadField, context: Context) {
        // While it's going, it keeps the keys it had: an empty pad collapsed mid-animation.
        if isActive { field.setPad(pad) }
        field.onClose = onClose
        field.wantsFocus = isActive
        if isActive, !field.isFirstResponder {
            // Not during the update: taking first responder from a SwiftUI text field mid-update
            // is undefined.
            DispatchQueue.main.async {
                if field.wantsFocus, !field.isFirstResponder, field.window != nil { field.becomeFirstResponder() }
            }
        } else if !isActive, field.isFirstResponder {
            field.resignOnPurpose()
        }
    }

    static func dismantleUIView(_ field: PadField, coordinator: ()) {
        if field.isFirstResponder { field.resignOnPurpose() }
    }
}

private final class PadField: UITextField, UITextFieldDelegate {
    var onClose: () -> Void = {}
    var wantsFocus = false

    private var isResigningOnPurpose = false
    private let hosting = UIHostingController(rootView: AnyView(EmptyView()))
    private lazy var container: UIInputView = {
        let view = UIInputView(frame: CGRect(x: 0, y: 0, width: 0, height: 300), inputViewStyle: .keyboard)
        view.allowsSelfSizing = true
        view.translatesAutoresizingMaskIntoConstraints = false
        hosting.view.backgroundColor = .clear
        hosting.sizingOptions = .intrinsicContentSize
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
        return view
    }()

    init() {
        super.init(frame: .zero)
        delegate = self
        tintColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setPad(_ pad: AnyView) {
        hosting.rootView = pad
    }

    func resignOnPurpose() {
        isResigningOnPurpose = true
        resignFirstResponder()
        isResigningOnPurpose = false
    }

    override var inputView: UIView? {
        get { container }
        set {}
    }

    override var inputAccessoryView: UIView? {
        get { nil }
        set {}
    }

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }

    func textFieldDidEndEditing(_ textField: UITextField) {
        wantsFocus = false
        if !isResigningOnPurpose { onClose() }
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        false
    }
}
