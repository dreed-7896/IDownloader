//
//  SANavigationController.swift
//  IDownloader
//
//  Created by Daniil Vinogradov on 15.02.2020.
//  Copyright © 2020  XITRIX. All rights reserved.
//

import UIKit

/// Swipe Anywhere - to close view controller
public class SANavigationController: UINavigationController {
    var locker = true
    private var transitionStartedAt: Date?
    private var isPerformingNavigationTransition: Bool {
        get { transitionStartedAt.map { Date().timeIntervalSince($0) < 1 } ?? false }
        set { transitionStartedAt = newValue ? Date() : nil }
    }

    /// A push is ignored only while a transition is really running. The flag expires on its own
    /// because UIKit can skip `didShow` (for example when the stack changes off screen).
    var canPerformNavigationTransition: Bool {
        !isPerformingNavigationTransition && transitionCoordinator == nil
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if transitionCoordinator == nil { transitionStartedAt = nil }
    }

    override public func viewDidLoad() {
        super.viewDidLoad()

        // Glitchy behaviour on iOS less than 11
        if #available(iOS 11, *) {
            self.view.addGestureRecognizer(self.fullScreenPanGestureRecognizer)
            fullScreenPanGestureRecognizer.delegate = self
            delegate = self
        }
        // A custom back button turns UIKit's edge swipe off; this keeps it working.
        interactivePopGestureRecognizer?.delegate = self
    }

    override public func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
        // The screen coming into view; ones further down get theirs as they're shown (willShow).
        if viewControllers.count > 1, let top = viewControllers.last {
            top.loadViewIfNeeded()
            installBackButtonIfNeeded(on: top)
        }
        super.setViewControllers(viewControllers, animated: animated)
    }

    /// Pushed screens get a round back button at the bar's leading margin, in place of the system
    /// one (whose custom image UIKit places off-center). Screens with their own leading items keep them.
    func installBackButtonIfNeeded(on viewController: UIViewController) {
        let item = viewController.navigationItem
        if item.leftBarButtonItem is RoundBackBarButtonItem { return }
        guard !item.hidesBackButton,
              item.leftBarButtonItems?.isEmpty ?? true,
              item.leadingItemGroups.isEmpty
        else { return }
        item.leftBarButtonItem = RoundBackBarButtonItem(onTap: { [weak self, weak viewController] in
            guard let self, let viewController, self.topViewController === viewController else { return }
            self.popViewController(animated: true)
        })
    }

    private lazy var fullScreenPanGestureRecognizer: UIPanGestureRecognizer = {
        let gestureRecognizer = UIPanGestureRecognizer()

        if let cachedInteractionController = self.value(forKey: "_cachedInteractionController") as? NSObject {
            let selector = Selector(("handleNavigationTransition:"))
            if cachedInteractionController.responds(to: selector) {
                gestureRecognizer.addTarget(cachedInteractionController, action: selector)
            }
        }

        return gestureRecognizer
    }()

    override public func pushViewController(_ viewController: UIViewController, animated: Bool) {
        guard canPerformNavigationTransition else { return }

        isPerformingNavigationTransition = true
        locker = true
        if !viewControllers.isEmpty {
            // After viewDidLoad, so a screen that sets up its own leading items keeps them.
            viewController.loadViewIfNeeded()
            installBackButtonIfNeeded(on: viewController)
        }
        super.pushViewController(viewController, animated: animated)

        if transitionCoordinator == nil {
            finishNavigationTransition()
        }
    }
}

extension SANavigationController: UINavigationControllerDelegate {
    public func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        isPerformingNavigationTransition = true
        if viewControllers.first !== viewController { installBackButtonIfNeeded(on: viewController) }
    }

    public func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        fullScreenPanGestureRecognizer.isEnabled = viewControllers.count > 1
        finishNavigationTransition()
    }
}

extension SANavigationController: UIGestureRecognizerDelegate {
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // Do not allow pop if navigation is process of transition
        guard transitionCoordinator == nil else { return false }

        // Do not allow to pop root controller
        guard viewControllers.count > 1 else { return false }

        // Do not allow pop if back button overriten (the round back button is still a back button)
        let leftItem = viewControllers.last?.navigationItem.leftBarButtonItem
        guard leftItem == nil || leftItem is RoundBackBarButtonItem else { return false }

        // UIKit's own edge swipe
        if gestureRecognizer === interactivePopGestureRecognizer { return true }

        // Do not allow pop if it locked
        guard !locker else { return false }

        var isLeftToRight = true
        if #available(iOS 10.0, *) {
            isLeftToRight = view.effectiveUserInterfaceLayoutDirection == .leftToRight
        }

        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }

        let velocity = pan.velocity(in: view)

        // Do not allow vertical swipes
        guard abs(velocity.x) > abs(velocity.y) else { return false }

        if isLeftToRight {
            return velocity.x > 0
        } else {
            return velocity.x < 0
        }
    }
}

private extension SANavigationController {
    func finishNavigationTransition() {
        // UIKit can still be flushing navigation-bar constraints from didShow.
        // Keep the transition locked until the next main-queue turn.
        DispatchQueue.main.async { [weak self] in
            self?.isPerformingNavigationTransition = false
        }
    }
}

/// The app's back button: a round button with a chevron, placed by the bar like any other item.
final class RoundBackBarButtonItem: UIBarButtonItem {
    private var onTap: (() -> Void)?

    convenience init(onTap: @escaping () -> Void) {
        self.init()
        self.onTap = onTap
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.plain()
        configuration.image = (Icon.back.image(20) ?? UIImage(systemName: "chevron.left"))?.withRenderingMode(.alwaysTemplate)
        configuration.baseForegroundColor = SColor.text
        configuration.contentInsets = .zero
        configuration.background.backgroundColor = SColor.s2
        configuration.background.strokeColor = SColor.border
        configuration.background.strokeWidth = 1
        configuration.background.cornerRadius = 18
        configuration.cornerStyle = .fixed
        button.configuration = configuration
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 36),
            button.heightAnchor.constraint(equalToConstant: 36)
        ])
        button.accessibilityLabel = "Back"
        button.addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .touchUpInside)
        customView = button
        accessibilityLabel = button.accessibilityLabel
    }
}
