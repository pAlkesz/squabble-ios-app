import SwiftUI
import UIKit

extension View {
    /// Shows `pad` as the keyboard while `isActive`: iOS's own input view, so going from a text
    /// field to an amount and back swaps keyboards the way the system's own do, and whatever sits
    /// in a bottom safe-area bar rides on it. A pad in a bar of the page's own was animated apart
    /// from the keyboard, and the bar above them jumped.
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

    /// The system keyboard's height as last seen at this screen width, kept between launches:
    /// the pad takes it, so the bar riding on top stays put as one replaces the other. Until
    /// one has been up, the pad's own.
    private static var systemKeyboardHeight: CGFloat {
        get { UserDefaults.standard.double(forKey: heightKey) }
        set { UserDefaults.standard.set(newValue, forKey: heightKey) }
    }

    private static var heightKey: String {
        let width = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.effectiveGeometry.coordinateSpace.bounds.width ?? 0
        return "padKeyboard.systemKeyboardHeight.\(Int(width))"
    }

    private var isResigningOnPurpose = false
    private let hosting = UIHostingController(rootView: AnyView(EmptyView()))
    private var matchHeight: NSLayoutConstraint?
    private lazy var container: UIInputView = {
        let view = UIInputView(frame: CGRect(x: 0, y: 0, width: 0, height: 300), inputViewStyle: .keyboard)
        view.allowsSelfSizing = true
        view.translatesAutoresizingMaskIntoConstraints = false
        hosting.view.backgroundColor = .clear
        hosting.sizingOptions = .intrinsicContentSize
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        // As tall as the system keyboard, the margins around the keys giving way; until one has
        // been seen, as short as the keys allow.
        let shortest = view.heightAnchor.constraint(equalToConstant: 0)
        shortest.priority = UILayoutPriority(1)
        let match = view.heightAnchor.constraint(equalToConstant: Self.systemKeyboardHeight)
        match.priority = UILayoutPriority(900)
        match.isActive = Self.systemKeyboardHeight > 0
        matchHeight = match
        let top = hosting.view.topAnchor.constraint(equalTo: view.topAnchor, constant: 10)
        top.priority = UILayoutPriority(750)
        let bottom = hosting.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        bottom.priority = UILayoutPriority(740)
        NSLayoutConstraint.activate([
            top,
            bottom,
            hosting.view.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 2),
            hosting.view.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -2),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shortest,
        ])
        return view
    }()

    init() {
        super.init(frame: .zero)
        delegate = self
        tintColor = .clear
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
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
        get {
            if let matchHeight, Self.systemKeyboardHeight > 0 {
                matchHeight.constant = Self.systemKeyboardHeight
                matchHeight.isActive = true
            }
            return container
        }
        set {}
    }

    override var inputAccessoryView: UIView? {
        get { nil }
        set {}
    }

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }

    @objc private func keyboardWillChange(_ note: Notification) {
        guard !isFirstResponder,
              let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let screen = window?.windowScene?.screen,
              frame.minY < screen.bounds.maxY - 1, frame.height > 200
        else { return }
        // Any field's but a pad's: a pad's own height would only ever confirm itself.
        Self.found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.padKeyboardFindFirstResponder), to: nil, from: nil, for: nil)
        guard !(Self.found is PadField) else { return }
        Self.systemKeyboardHeight = frame.height
    }

    fileprivate static weak var found: UIResponder?

    func textFieldDidEndEditing(_ textField: UITextField) {
        wantsFocus = false
        if !isResigningOnPurpose { onClose() }
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        false
    }
}

private extension UIResponder {
    @objc func padKeyboardFindFirstResponder() {
        PadField.found = self
    }
}
