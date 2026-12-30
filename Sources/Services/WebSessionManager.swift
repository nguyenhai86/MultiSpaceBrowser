import Foundation
import Network
import UIKit
import WebKit

struct NavigationHistoryItem: Identifiable {
    let id: Int
    let title: String
    let urlString: String
    let item: WKBackForwardListItem

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        if let url = URL(string: urlString), let host = url.host, !host.isEmpty {
            return host
        }
        return urlString
    }
}

@MainActor
final class SpaceWebSession: NSObject, ObservableObject {
    let spaceID: UUID
    let webView: WKWebView
    let proxyConfig: SpaceProxyConfig

    @Published var currentURLString: String
    @Published var pageTitle: String = ""
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0.0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var backListItems: [NavigationHistoryItem] = []
    @Published var forwardListItems: [NavigationHistoryItem] = []
    @Published var useDesktopMode: Bool
    @Published var pageZoom: Double
    @Published var autoRefreshInterval: Int
    @Published var loadError: String?
    @Published var popupWebView: WKWebView?
    @Published var popupTitle: String = ""

    var onURLChanged: ((String) -> Void)?
    weak var downloadManager: DownloadManager?

    private var observations: [NSKeyValueObservation] = []
    private var popupObservations: [NSKeyValueObservation] = []
    private var autoRefreshTask: Task<Void, Never>?
    private let refreshControl = UIRefreshControl()

    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15"

    init(
        space: WebSpace,
        downloadManager: DownloadManager? = nil,
        onURLChanged: ((String) -> Void)? = nil
    ) {
        self.spaceID = space.id
        self.proxyConfig = space.proxy
        self.currentURLString = space.effectiveURLString
        self.useDesktopMode = space.useDesktopMode
        self.pageZoom = space.pageZoom
        self.autoRefreshInterval = space.autoRefreshInterval
        self.downloadManager = downloadManager
        self.onURLChanged = onURLChanged

        let config = WKWebViewConfiguration()
        // iOS 17+ native persistent isolated data store keyed by UUID.
        // Cookies, LocalStorage, IndexedDB, Cache are isolated and persisted across app launches.
        let dataStore = WKWebsiteDataStore(forIdentifier: space.id)
        if let networkProxy = space.proxy.makeNetworkProxyConfiguration() {
            dataStore.proxyConfigurations = [networkProxy]
        } else {
            dataStore.proxyConfigurations = []
        }
        config.websiteDataStore = dataStore
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.defaultWebpagePreferences.preferredContentMode = space.useDesktopMode ? .desktop : .mobile
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.allowsLinkPreview = true
        wv.pageZoom = CGFloat(space.pageZoom)
        if space.useDesktopMode {
            wv.customUserAgent = Self.desktopUserAgent
        }
        self.webView = wv

        super.init()

        wv.navigationDelegate = self
        wv.uiDelegate = self

        refreshControl.addTarget(self, action: #selector(handlePullToRefresh(_:)), for: .valueChanged)
        wv.scrollView.refreshControl = refreshControl

        setupObservers()
        load(urlString: space.effectiveURLString)
        restartAutoRefreshLoop()
    }

    @objc private func handlePullToRefresh(_ sender: UIRefreshControl) {
        loadError = nil
        if webView.url != nil {
            webView.reload()
        } else {
            load(urlString: currentURLString)
        }
    }

    private func endRefreshingIfNeeded() {
        if refreshControl.isRefreshing {
            refreshControl.endRefreshing()
        }
    }

    private func setupObservers() {
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
                let newURL = webView.url?.absoluteString
                Task { @MainActor [weak self] in
                    guard let self, let newURL, !newURL.isEmpty, newURL != "about:blank" else { return }
                    self.currentURLString = newURL
                    self.onURLChanged?(newURL)
                    self.refreshBackForwardLists()
                }
            },
            webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
                let newTitle = webView.title ?? ""
                Task { @MainActor [weak self] in
                    self?.pageTitle = newTitle
                    self?.refreshBackForwardLists()
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
                let loading = webView.isLoading
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isLoading = loading
                    if !loading {
                        self.endRefreshingIfNeeded()
                        self.refreshBackForwardLists()
                    }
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
                    self?.refreshBackForwardLists()
                }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] webView, _ in
                let forward = webView.canGoForward
                Task { @MainActor [weak self] in
                    self?.canGoForward = forward
                    self?.refreshBackForwardLists()
                }
            }
        ]
    }

    private func refreshBackForwardLists() {
        let backList = webView.backForwardList.backList.reversed().prefix(15)
        backListItems = backList.enumerated().map { index, item in
            NavigationHistoryItem(
                id: index,
                title: item.title ?? "",
                urlString: item.url.absoluteString,
                item: item
            )
        }

        let forwardList = webView.backForwardList.forwardList.prefix(15)
        forwardListItems = forwardList.enumerated().map { index, item in
            NavigationHistoryItem(
                id: index,
                title: item.title ?? "",
                urlString: item.url.absoluteString,
                item: item
            )
        }
    }

    func load(urlString: String) {
        let normalized = URLHelper.normalize(urlString)
        guard let url = URL(string: normalized) else { return }
        loadError = nil
        currentURLString = normalized
        webView.load(URLRequest(url: url))
    }

    func reload() {
        loadError = nil
        if webView.url != nil {
            webView.reload()
        } else {
            load(urlString: currentURLString)
        }
    }

    func reloadOrStop() {
        if isLoading {
            webView.stopLoading()
            endRefreshingIfNeeded()
        } else {
            reload()
        }
    }

    func goBack() {
        guard webView.canGoBack else { return }
        loadError = nil
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        loadError = nil
        webView.goForward()
    }

    func go(to item: WKBackForwardListItem) {
        loadError = nil
        webView.go(to: item)
    }

    func setDesktopMode(_ enabled: Bool, reload: Bool = true) {
        guard useDesktopMode != enabled else { return }
        useDesktopMode = enabled
        webView.configuration.defaultWebpagePreferences.preferredContentMode = enabled ? .desktop : .mobile
        webView.customUserAgent = enabled ? Self.desktopUserAgent : nil
        if reload {
            self.reload()
        }
    }

    func setPageZoom(_ zoom: Double) {
        let clamped = WebSpace.clampedZoom(zoom)
        guard abs(pageZoom - clamped) > 0.001 else { return }
        pageZoom = clamped
        webView.pageZoom = CGFloat(clamped)
    }

    func setAutoRefreshInterval(_ seconds: Int) {
        let normalized = max(0, seconds)
        guard autoRefreshInterval != normalized else { return }
        autoRefreshInterval = normalized
        restartAutoRefreshLoop()
    }

    private func restartAutoRefreshLoop() {
        autoRefreshTask?.cancel()
        autoRefreshTask = nil

        let interval = autoRefreshInterval
        guard interval > 0 else { return }

        autoRefreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled, let self else { break }
                if !self.isLoading && self.popupWebView == nil {
                    self.reload()
                }
            }
        }
    }

    func closePopup() {
        popupObservations.removeAll()
        if let popup = popupWebView {
            popup.stopLoading()
            popup.navigationDelegate = nil
            popup.uiDelegate = nil
            popup.removeFromSuperview()
        }
        popupWebView = nil
        popupTitle = ""
    }

    func openPopupInMainTab() {
        guard let url = popupWebView?.url?.absoluteString, !url.isEmpty, url != "about:blank" else {
            closePopup()
            return
        }
        closePopup()
        load(urlString: url)
    }

    func clearWebsiteData() async {
        closePopup()
        let dataStore = webView.configuration.websiteDataStore
        let allTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            dataStore.removeData(ofTypes: allTypes, modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
    }

    func teardown() {
        autoRefreshTask?.cancel()
        autoRefreshTask = nil
        closePopup()
        observations.removeAll()
        endRefreshingIfNeeded()
        webView.scrollView.refreshControl = nil
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.removeFromSuperview()
    }

    private func friendlyErrorMessage(for error: NSError) -> String {
        if proxyConfig.isEnabled {
            return "\(error.localizedDescription)\n\nKiểm tra lại cấu hình Proxy (\(proxyConfig.displaySummary ?? "")) của phân vùng này."
        }
        return error.localizedDescription
    }

    private func shouldIgnoreNavigationError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return true
        }
        // WebKitErrorFrameLoadInterruptedByPolicyChange (e.g. converted to download) or plug-in handled load
        if nsError.domain == "WebKitErrorDomain" && (nsError.code == 102 || nsError.code == 204) {
            return true
        }
        return false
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
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }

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

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.canShowMIMEType {
            decisionHandler(.allow)
        } else {
            decisionHandler(.download)
        }
    }

    func webView(
        _ webView: WKWebView,
        navigationAction: WKNavigationAction,
        didBecome download: WKDownload
    ) {
        downloadManager?.attach(download)
    }

    func webView(
        _ webView: WKWebView,
        navigationResponse: WKNavigationResponse,
        didBecome download: WKDownload
    ) {
        downloadManager?.attach(download)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loadError = nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loadError = nil
        refreshBackForwardLists()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loadError = nil
        endRefreshingIfNeeded()
        refreshBackForwardLists()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard webView === self.webView else { return }
        endRefreshingIfNeeded()
        guard !shouldIgnoreNavigationError(error) else { return }
        loadError = friendlyErrorMessage(for: error as NSError)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard webView === self.webView else { return }
        endRefreshingIfNeeded()
        guard !shouldIgnoreNavigationError(error) else { return }
        loadError = friendlyErrorMessage(for: error as NSError)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === self.popupWebView {
            closePopup()
            return
        }
        // Automatically recover if iOS terminated the WebContent process under memory pressure.
        webView.reload()
    }
}

extension SpaceWebSession: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // Create a real popup WKWebView sharing the same isolated WKWebsiteDataStore
        // so OAuth popups (Google/Facebook/Apple) keep window.opener and window.close() intact.
        closePopup()

        let popup = WKWebView(frame: .zero, configuration: configuration)
        popup.allowsBackForwardNavigationGestures = true
        popup.navigationDelegate = self
        popup.uiDelegate = self
        if useDesktopMode {
            popup.customUserAgent = Self.desktopUserAgent
        }

        popupObservations = [
            popup.observe(\.title, options: [.new]) { [weak self] wv, _ in
                let title = wv.title ?? ""
                let host = wv.url?.host ?? ""
                Task { @MainActor [weak self] in
                    self?.popupTitle = title.isEmpty ? host : title
                }
            },
            popup.observe(\.url, options: [.new]) { [weak self] wv, _ in
                let host = wv.url?.host ?? ""
                let title = wv.title ?? ""
                Task { @MainActor [weak self] in
                    if title.isEmpty && !host.isEmpty {
                        self?.popupTitle = host
                    }
                }
            }
        ]

        popupTitle = navigationAction.request.url?.host ?? "Cửa sổ đăng nhập"
        popupWebView = popup
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === popupWebView {
            closePopup()
        }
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
    private let maxSessionsKey = "MultiSpaceBrowser.maxConcurrentSessions"

    @Published private(set) var loadedSpaceIDs: Set<UUID> = []
    @Published private(set) var sessionRevision: Int = 0
    @Published var maxConcurrentSessions: Int {
        didSet {
            UserDefaults.standard.set(maxConcurrentSessions, forKey: maxSessionsKey)
        }
    }

    weak var downloadManager: DownloadManager?

    private var sessions: [UUID: SpaceWebSession] = [:]
    private var accessOrder: [UUID] = []

    static let memoryLimitOptions: [(limit: Int, label: String)] = [
        (3, "Tối đa 3 phân vùng (Tiết kiệm RAM)"),
        (6, "Tối đa 6 phân vùng (Mặc định)"),
        (10, "Tối đa 10 phân vùng"),
        (0, "Không giới hạn")
    ]

    init() {
        if UserDefaults.standard.object(forKey: maxSessionsKey) != nil {
            self.maxConcurrentSessions = UserDefaults.standard.integer(forKey: maxSessionsKey)
        } else {
            self.maxConcurrentSessions = 6
        }
    }

    func session(
        for space: WebSpace,
        downloadManager: DownloadManager? = nil,
        onURLChanged: @escaping (String) -> Void
    ) -> SpaceWebSession {
        if let downloadManager {
            self.downloadManager = downloadManager
        }
        let activeDownloadManager = downloadManager ?? self.downloadManager
        recordAccess(space.id)

        if let existing = sessions[space.id] {
            if existing.proxyConfig == space.proxy {
                existing.onURLChanged = onURLChanged
                existing.downloadManager = activeDownloadManager
                existing.setDesktopMode(space.useDesktopMode, reload: false)
                existing.setPageZoom(space.pageZoom)
                existing.setAutoRefreshInterval(space.autoRefreshInterval)
                return existing
            } else {
                existing.teardown()
                sessions.removeValue(forKey: space.id)
            }
        }

        let created = SpaceWebSession(
            space: space,
            downloadManager: activeDownloadManager,
            onURLChanged: onURLChanged
        )
        sessions[space.id] = created
        let id = space.id
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.loadedSpaceIDs.insert(id)
            self.evictOverflowIfNeeded(keeping: id)
        }
        return created
    }

    func isLoaded(_ id: UUID) -> Bool {
        loadedSpaceIDs.contains(id)
    }

    func backgroundLoadedCount(excluding activeID: UUID?) -> Int {
        guard let activeID else { return loadedSpaceIDs.count }
        return loadedSpaceIDs.subtracting([activeID]).count
    }

    @discardableResult
    func unloadInactiveSessions(except activeID: UUID?) -> Int {
        let keysToUnload = sessions.keys.filter { $0 != activeID }
        for key in keysToUnload {
            if let removed = sessions.removeValue(forKey: key) {
                removed.teardown()
            }
            accessOrder.removeAll { $0 == key }
            loadedSpaceIDs.remove(key)
        }
        return keysToUnload.count
    }

    func enforceLimit(keeping activeID: UUID?) {
        evictOverflowIfNeeded(keeping: activeID)
    }

    private func recordAccess(_ id: UUID) {
        accessOrder.removeAll { $0 == id }
        accessOrder.append(id)
    }

    private func evictOverflowIfNeeded(keeping activeID: UUID?) {
        guard maxConcurrentSessions > 0 else { return }
        while sessions.count > maxConcurrentSessions {
            guard let victimID = accessOrder.first(where: { $0 != activeID }) else {
                break
            }
            if let removed = sessions.removeValue(forKey: victimID) {
                removed.teardown()
            }
            accessOrder.removeAll { $0 == victimID }
            loadedSpaceIDs.remove(victimID)
        }
    }

    func syncUpdatedSpace(_ space: WebSpace, homeURLChanged: Bool, proxyChanged: Bool = false) {
        guard let existing = sessions[space.id] else { return }
        if proxyChanged {
            existing.teardown()
            sessions.removeValue(forKey: space.id)
            loadedSpaceIDs.remove(space.id)
            sessionRevision += 1
            return
        }
        existing.setDesktopMode(space.useDesktopMode, reload: !homeURLChanged)
        existing.setPageZoom(space.pageZoom)
        existing.setAutoRefreshInterval(space.autoRefreshInterval)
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
        accessOrder.removeAll { $0 == spaceID }
        loadedSpaceIDs.remove(spaceID)

        // Allow WKWebView to finish deallocating before removing the underlying persistent store.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            WKWebsiteDataStore.remove(forIdentifier: spaceID) { _ in }
        }
    }
}
