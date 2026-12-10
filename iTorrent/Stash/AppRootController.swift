//
//  AppRootController.swift
//  Drift
//
//  Downloads is the app: a navigation stack with the downloads list at its root, from which
//  details, files, the player and settings push in. The browser is a layer on top that slides
//  up from the Browser button at the bottom of Downloads and slides back down from the
//  Downloads button on the browser's dock. Tabs and pages stay loaded while it is down.
//

import Combine
import LibTorrent
import MvvmFoundation
import UIKit

/// The Downloads stack. Screens that ask for a "detail" (built for the old split view) push here.
final class DownloadsNavigationController: BaseNavigationController {
    override func showDetailViewController(_ vc: UIViewController, sender: Any?) {
        // A wrapped controller is a new detail "root": it replaces whatever detail is open.
        if let navigation = vc as? UINavigationController, let top = navigation.topViewController {
            navigation.setViewControllers([], animated: false)
            if let root = viewControllers.first, viewControllers.count > 1 {
                setViewControllers([root, top], animated: true)
            } else {
                pushViewController(top, animated: true)
            }
        } else {
            pushViewController(vc, animated: true)
        }
    }
}

final class AppRootController: UIViewController {
    private(set) static weak var current: AppRootController?

    let browser = BrowserViewController()
    let downloads: DownloadsNavigationController
    /// The browser covers Downloads.
    @Published private(set) var isBrowserVisible = false

    private var isBrowserEmbedded = false
    /// Darkens Downloads while the browser slides over it.
    private let dimmingView = UIView()
    private static let cornerRadius: CGFloat = 34

    init(downloadsRoot: UIViewController) {
        downloads = DownloadsNavigationController()
        downloads.viewControllers = [downloadsRoot]
        super.init(nibName: nil, bundle: nil)
        Self.current = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        addChild(downloads)
        downloads.view.frame = view.bounds
        downloads.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        downloads.view.layer.cornerCurve = .continuous
        view.addSubview(downloads.view)
        downloads.didMove(toParent: self)

        dimmingView.backgroundColor = .black
        dimmingView.alpha = 0
        dimmingView.isUserInteractionEnabled = false
        dimmingView.frame = view.bounds
        dimmingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(dimmingView)
    }

    override var childForStatusBarStyle: UIViewController? { isBrowserVisible ? browser : downloads }
    override var childForHomeIndicatorAutoHidden: UIViewController? { isBrowserVisible ? browser : downloads }

    var isShowingDownloads: Bool { !isBrowserVisible }

    // MARK: - Browser layer

    /// Adds the browser the first time it's opened, so launching straight into Downloads stays light.
    private func embedBrowserIfNeeded() {
        guard !isBrowserEmbedded else { return }
        isBrowserEmbedded = true
        addChild(browser)
        browser.view.frame = view.bounds
        browser.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        browser.view.layer.cornerCurve = .continuous
        browser.view.clipsToBounds = true
        browser.view.isHidden = true
        view.addSubview(browser.view)
        browser.didMove(toParent: self)
    }

    /// Slides the browser up over Downloads.
    func showBrowser(animated: Bool = true, completion: (() -> Void)? = nil) {
        embedBrowserIfNeeded()
        guard !isBrowserVisible else {
            completion?()
            return
        }
        isBrowserVisible = true
        downloads.view.endEditing(true)
        let browserView: UIView = browser.view
        let downloadsView: UIView = downloads.view
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        if browserView.isHidden {
            // Start below the screen (or transparent), unless it's still on its way down.
            if reduceMotion { browserView.alpha = 0 } else { browserView.transform = CGAffineTransform(translationX: 0, y: view.bounds.height) }
            browserView.isHidden = false
        }
        browserView.layer.cornerRadius = Self.cornerRadius
        downloadsView.clipsToBounds = true
        view.isUserInteractionEnabled = false

        let changes = {
            browserView.transform = .identity
            browserView.alpha = 1
            if !reduceMotion {
                downloadsView.transform = CGAffineTransform(scaleX: 0.93, y: 0.93)
                downloadsView.layer.cornerRadius = Self.cornerRadius
            }
            self.dimmingView.alpha = 0.4
            self.setNeedsStatusBarAppearanceUpdate()
            self.setNeedsUpdateOfHomeIndicatorAutoHidden()
        }
        let finish = {
            self.view.isUserInteractionEnabled = true
            // Hiding started before this finished: leave the views to it.
            guard self.isBrowserVisible else { return }
            browserView.layer.cornerRadius = 0
            // Hidden underneath: not drawn and not reachable with VoiceOver.
            downloadsView.isHidden = true
            UIAccessibility.post(notification: .screenChanged, argument: nil)
            completion?()
        }
        guard animated else {
            changes()
            finish()
            return
        }
        UIView.animate(withDuration: reduceMotion ? 0.25 : 0.5, delay: 0, usingSpringWithDamping: reduceMotion ? 1 : 0.92,
                       initialSpringVelocity: 0, options: [.beginFromCurrentState, .curveEaseOut], animations: changes) { _ in finish() }
    }

    /// Slides the browser down, back to Downloads.
    func hideBrowser(animated: Bool = true, completion: (() -> Void)? = nil) {
        guard isBrowserVisible else {
            completion?()
            return
        }
        isBrowserVisible = false
        browser.view.endEditing(true)
        let browserView: UIView = browser.view
        let downloadsView: UIView = downloads.view
        downloadsView.isHidden = false
        browserView.layer.cornerRadius = Self.cornerRadius

        let changes = {
            if UIAccessibility.isReduceMotionEnabled {
                browserView.alpha = 0
            } else {
                browserView.transform = CGAffineTransform(translationX: 0, y: self.view.bounds.height)
            }
            downloadsView.transform = .identity
            downloadsView.layer.cornerRadius = 0
            self.dimmingView.alpha = 0
            self.setNeedsStatusBarAppearanceUpdate()
            self.setNeedsUpdateOfHomeIndicatorAutoHidden()
        }
        let finish = {
            // Showing started again before this finished: leave the views to it.
            guard !self.isBrowserVisible else { return }
            browserView.isHidden = true
            browserView.transform = .identity
            browserView.alpha = 1
            browserView.layer.cornerRadius = 0
            downloadsView.clipsToBounds = false
            UIAccessibility.post(notification: .screenChanged, argument: nil)
            completion?()
        }
        guard animated else {
            changes()
            finish()
            return
        }
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0.25 : 0.42, delay: 0,
                       usingSpringWithDamping: 1, initialSpringVelocity: 0,
                       options: [.beginFromCurrentState, .curveEaseOut], animations: changes) { _ in finish() }
    }

    // MARK: - Navigation

    /// Brings Downloads to the front: closes anything presented and slides the browser away.
    /// `completion` runs right away (with the browser sliding down) so a pushed screen moves in together.
    func showDownloads(completion: (() -> Void)? = nil) {
        let reveal = { [weak self] in
            guard let self else { return }
            self.hideBrowser()
            completion?()
        }
        if presentedViewController != nil { dismiss(animated: false, completion: reveal) } else { reveal() }
    }

    func hideDownloads() {
        showBrowser()
    }

    /// Opens `url` in a new browser tab. Returns false if there's no browser.
    @discardableResult
    static func openInBrowser(_ url: URL) -> Bool {
        guard let current else { return false }
        let open = {
            current.showBrowser()
            current.browser.open(url, inNewTab: true)
        }
        if current.presentedViewController != nil { current.dismiss(animated: true, completion: open) } else { open() }
        return true
    }

    // Download screens open inside the Downloads stack.
    override func showDetailViewController(_ vc: UIViewController, sender: Any?) {
        showDownloads { [weak self] in self?.downloads.showDetailViewController(vc, sender: sender) }
    }
}

extension UIWindow {
    /// The Downloads navigation stack.
    var downloadsNavigationController: UINavigationController? {
        (rootViewController as? AppRootController)?.downloads
    }
}
