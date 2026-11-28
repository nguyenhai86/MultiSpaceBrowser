import Foundation
import WebKit
import UIKit

@MainActor
final class SpaceWebSession: NSObject, ObservableObject {
    let spaceID: UUID
    let webView: WKWebView

    @Published var currentURLString: String
    @Published var pageTitle: String = ""
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0.0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var useDesktopMode: Bool

    var onURLChanged: ((String) -> Void)?

    private var observations: [NSKeyValueObservation] = []

    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15"

    init(space: WebSpace, onURLChanged: ((String) -> Void)? = nil) {
        self.spaceID = space.id
        self.currentURLString = space.effectiveURLString
        self.useDesktopMode = space.useDesktopMode
        self.onURLChanged = onURLChanged

        let config = WKWebViewConfiguration()
        // iOS 17+ native persistent isolated data store keyed by UUID.
        // Cookies, LocalStorage, IndexedDB, Cache are isolated and persisted across app launches.
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: space.id)
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.defaultWebpagePreferences.preferredContentMode = space.useDesktopMode ? .desktop : .mobile
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.allowsLinkPreview = true
        if space.useDesktopMode {
            wv.customUserAgent = Self.desktopUserAgent
        }
        self.webView = wv

        super.init()

        wv.navigationDelegate = self
        wv.uiDelegate = self

        setupObservers()
        load(urlString: space.effectiveURLString)
    }

    private func setupObservers() {
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
                let newURL = webView.url?.absoluteString
                Task { @MainActor [weak self] in
                    guard let self, let newURL, !newURL.isEmpty, newURL != "about:blank" else { return }
                    self.currentURLString = newURL
                    self.onURLChanged?(newURL)
                }
            },
            webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
                let newTitle = webView.title ?? ""
                Task { @MainActor [weak self] in
                    self?.pageTitle = newTitle
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
                let loading = webView.isLoading
                Task { @MainActor [weak self] in
                    self?.isLoading = loading
                }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
                let progress = webView.estimatedProgress
                Task { @MainActor [weak self] in
                    self?.estimatedProgress = progress
                }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] webView, _ in
                let back = webView.canGoBack
                Task { @MainActor [weak self] in
                    self?.canGoBack = back
                }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] webView, _ in
                let forward = webView.canGoForward
                Task { @MainActor [weak self] in
                    self?.canGoForward = forward
                }
            }
        ]
    }

    func load(urlString: String) {
        let normalized = URLHelper.normalize(urlString)
        guard let url = URL(string: normalized) else { return }
        currentURLString = normalized
        webView.load(URLRequest(url: url))
    }

    func setDesktopMode(_ enabled: Bool, reload: Bool = true) {
        guard useDesktopMode != enabled else { return }
        useDesktopMode = enabled
        webView.configuration.defaultWebpagePreferences.preferredContentMode = enabled ? .desktop : .mobile
        webView.customUserAgent = enabled ? Self.desktopUserAgent : nil
        if reload {
            webView.reload()
        }
    }

    func clearWebsiteData() async {
        let dataStore = webView.configuration.websiteDataStore
        let allTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            dataStore.removeData(ofTypes: allTypes, modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
    }

    func teardown() {
        observations.removeAll()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.removeFromSuperview()
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first
        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

extension SpaceWebSession: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        let scheme = (url.scheme ?? "").lowercased()
        let allowedWebSchemes: Set<String> = ["http", "https", "about", "blob", "data", "javascript"]

        if allowedWebSchemes.contains(scheme) {
            decisionHandler(.allow)
            return
        }

        if scheme == "mailto" || scheme == "tel" || scheme == "sms" {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }

        // Block external native-app deep links (e.g., fb://, shopee://) so logins stay inside this isolated space.
        decisionHandler(.cancel)
    }
}

extension SpaceWebSession: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil || !(navigationAction.targetFrame?.isMainFrame ?? true) {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        guard let presenter = topViewController() else {
            completionHandler()
            return
        }
        let alert = UIAlertController(
            title: frame.request.url?.host ?? "Thông báo",
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            completionHandler()
        })
        presenter.present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        guard let presenter = topViewController() else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(
            title: frame.request.url?.host ?? "Xác nhận",
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Hủy", style: .cancel) { _ in
            completionHandler(false)
        })
        alert.addAction(UIAlertAction(title: "Đồng ý", style: .default) { _ in
            completionHandler(true)
        })
        presenter.present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        guard let presenter = topViewController() else {
            completionHandler(nil)
            return
        }
        let alert = UIAlertController(
            title: frame.request.url?.host ?? "Nhập thông tin",
            message: prompt,
            preferredStyle: .alert
        )
        alert.addTextField { textField in
            textField.text = defaultText
        }
        alert.addAction(UIAlertAction(title: "Hủy", style: .cancel) { _ in
            completionHandler(nil)
        })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            completionHandler(alert.textFields?.first?.text)
        })
        presenter.present(alert, animated: true)
    }
}

@MainActor
final class WebSessionManager: ObservableObject {
    @Published private(set) var loadedSpaceIDs: Set<UUID> = []
    private var sessions: [UUID: SpaceWebSession] = [:]

    func session(for space: WebSpace, onURLChanged: @escaping (String) -> Void) -> SpaceWebSession {
        if let existing = sessions[space.id] {
            existing.onURLChanged = onURLChanged
            existing.setDesktopMode(space.useDesktopMode, reload: false)
            return existing
        }

        let created = SpaceWebSession(space: space, onURLChanged: onURLChanged)
        sessions[space.id] = created
        let id = space.id
        Task { @MainActor [weak self] in
            self?.loadedSpaceIDs.insert(id)
        }
        return created
    }

    func isLoaded(_ id: UUID) -> Bool {
        loadedSpaceIDs.contains(id)
    }

    func syncUpdatedSpace(_ space: WebSpace, homeURLChanged: Bool) {
        guard let existing = sessions[space.id] else { return }
        existing.setDesktopMode(space.useDesktopMode, reload: !homeURLChanged)
        if homeURLChanged {
            existing.load(urlString: space.homeURL)
        }
    }

    func clearData(for space: WebSpace) async {
        if let existing = sessions[space.id] {
            await existing.clearWebsiteData()
            existing.load(urlString: space.homeURL)
        } else {
            let store = WKWebsiteDataStore(forIdentifier: space.id)
            let allTypes = WKWebsiteDataStore.allWebsiteDataTypes()
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                store.removeData(ofTypes: allTypes, modifiedSince: .distantPast) {
                    continuation.resume()
                }
            }
        }
    }

    func destroyAndRemoveDataStore(for spaceID: UUID) {
        if let existing = sessions.removeValue(forKey: spaceID) {
            existing.teardown()
        }
        loadedSpaceIDs.remove(spaceID)

        // Allow WKWebView to finish deallocating before removing the underlying persistent store.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            WKWebsiteDataStore.remove(forIdentifier: spaceID) { _ in }
        }
    }
}
