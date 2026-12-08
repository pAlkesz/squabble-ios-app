import ObjectiveC
import SwiftUI
import UIKit

extension View {
    /// Put on a tab's root page: the tab bar shows there only. It goes as a page is pushed and
    /// comes back as the stack returns to the root; on an interactive swipe back, only once the
    /// finger lifts and the pop goes through, so it never sits over the page being dragged.
    ///
    /// SwiftUI's `toolbarVisibility(_:for: .tabBar)` only switches the bar once a page is up,
    /// which looks like a glitch, and SwiftUI's tab bar controller ignores UIKit's
    /// `hidesBottomBarWhenPushed`. So the tab's navigation controller tells the tab bar
    /// controller (`setTabBarHidden(_:animated:)`) as it's asked to change its stack.
    func tabBarOnlyAtRoot() -> some View {
        background { RootHook().frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

/// Finds the navigation controller holding the root page and switches the tracking on for it.
private struct RootHook: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> HookController {
        HookController()
    }

    func updateUIViewController(_ controller: HookController, context: Context) {}

    final class HookController: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            navigationController?.hidesTabBarAboveRoot = true
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            navigationController?.hidesTabBarAboveRoot = true
            // Back at the root, however it got here (a tab switch, a stack SwiftUI rebuilt).
            navigationController?.showTabBar(atDepth: navigationController?.viewControllers.count ?? 1, animated: animated)
        }

        /// A cancelled swipe back ends with the root disappearing again.
        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            navigationController?.showTabBar(atDepth: navigationController?.viewControllers.count ?? 1, animated: true)
        }
    }
}

extension UINavigationController {
    private static let swapImplementations: Void = {
        let pairs: [(Selector, Selector)] = [
            (#selector(pushViewController(_:animated:)), #selector(squabble_pushViewController(_:animated:))),
            (#selector(popViewController(animated:)), #selector(squabble_popViewController(animated:))),
            (#selector(popToViewController(_:animated:)), #selector(squabble_popToViewController(_:animated:))),
            (#selector(popToRootViewController(animated:)), #selector(squabble_popToRootViewController(animated:))),
            (#selector(setViewControllers(_:animated:)), #selector(squabble_setViewControllers(_:animated:))),
        ]
        for (original, replacement) in pairs {
            guard
                let originalMethod = class_getInstanceMethod(UINavigationController.self, original),
                let replacementMethod = class_getInstanceMethod(UINavigationController.self, replacement)
            else { continue }
            method_exchangeImplementations(originalMethod, replacementMethod)
        }
    }()

    nonisolated(unsafe) private static var hidesTabBarKey: UInt8 = 0

    /// Only navigation controllers this is switched on for are touched: sheets and the system's
    /// own stay as they are.
    fileprivate var hidesTabBarAboveRoot: Bool {
        get { objc_getAssociatedObject(self, &Self.hidesTabBarKey) as? Bool ?? false }
        set {
            _ = Self.swapImplementations
            objc_setAssociatedObject(self, &Self.hidesTabBarKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    /// The bar for a stack this deep, moved along with the push or pop under way. During an
    /// interactive pop it waits for the finger to lift, and stays hidden if the pop is cancelled.
    fileprivate func showTabBar(atDepth depth: Int, animated: Bool) {
        guard hidesTabBarAboveRoot, let tabBarController else { return }
        let hidden = depth > 1
        guard tabBarController.isTabBarHidden != hidden else { return }
        if !hidden, let coordinator = transitionCoordinator, coordinator.isInteractive {
            coordinator.notifyWhenInteractionChanges { [weak tabBarController] context in
                guard !context.isCancelled else { return }
                tabBarController?.setTabBarHidden(false, animated: true)
            }
            return
        }
        tabBarController.setTabBarHidden(hidden, animated: animated)
    }

    // After the swap, these names call UIKit's own implementations.
    @objc private func squabble_pushViewController(_ controller: UIViewController, animated: Bool) {
        squabble_pushViewController(controller, animated: animated)
        showTabBar(atDepth: viewControllers.count, animated: animated)
    }

    @objc private func squabble_popViewController(animated: Bool) -> UIViewController? {
        let popped = squabble_popViewController(animated: animated)
        showTabBar(atDepth: viewControllers.count, animated: animated)
        return popped
    }

    @objc private func squabble_popToViewController(_ controller: UIViewController, animated: Bool) -> [UIViewController]? {
        let popped = squabble_popToViewController(controller, animated: animated)
        showTabBar(atDepth: viewControllers.count, animated: animated)
        return popped
    }

    @objc private func squabble_popToRootViewController(animated: Bool) -> [UIViewController]? {
        let popped = squabble_popToRootViewController(animated: animated)
        showTabBar(atDepth: viewControllers.count, animated: animated)
        return popped
    }

    @objc private func squabble_setViewControllers(_ controllers: [UIViewController], animated: Bool) {
        squabble_setViewControllers(controllers, animated: animated)
        showTabBar(atDepth: controllers.count, animated: animated)
    }
}
