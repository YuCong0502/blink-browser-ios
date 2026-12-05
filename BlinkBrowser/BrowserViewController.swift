import UIKit
import WebKit

class BrowserViewController: UIViewController {
    
    // MARK: - Properties
    private var tabManager = TabManager()
    private var urlBar: URLBarView!
    private var webViewContainer: UIView!
    private var progressView: UIProgressView!
    private var currentWebView: WKWebView? { tabManager.activeTab?.webView }
    private var progressObservation: NSKeyValueObservation?
    private var titleObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    
    private let adBlocker = AdBlocker()

    /// muse.ai 及子域名豁免广告拦截注入（v3 修复：拦截规则曾导致对话列表空白）。
    private func isMuseDomain(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return host == "muse.ai" || host.hasSuffix(".muse.ai")
    }
    private let bookmarkManager = BookmarkManager()
    private let historyManager = HistoryManager()
    private let readingListManager = ReadingListManager()
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]
    
    /// v7 快照占位：盖在 web view 上方的上次页面截图，加载完成即淡出移除。
    private var snapshotOverlay: UIImageView?
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
        tabManager.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(saveTabsOnBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        if !tabManager.restoreTabs() {
            tabManager.createTab(url: MuseSettings.startPageURL)
        }
        // v7 快照占位：冷启动恢复时先盖上次截图，看起来秒开。
        showSnapshotOverlayIfNeeded()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func saveTabsOnBackground() {
        tabManager.saveTabs()
        // v7 快照占位：进后台时保存当前页面快照，供下次启动占位用。
        saveSnapshotIfNeeded()
    }
    
    override var prefersStatusBarHidden: Bool { false }
    override var preferredStatusBarStyle: UIStatusBarStyle { .default }
    
    // MARK: - UI Setup
    private func setupUI() {
        // WebView container
        webViewContainer = UIView()
        webViewContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webViewContainer)
        
        // Progress bar
        progressView = UIProgressView(progressViewStyle: .bar)
        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.tintColor = UIColor(red: 0, green: 0.48, blue: 1, alpha: 1)
        progressView.isHidden = true
        view.addSubview(progressView)
        
        // URL bar
        urlBar = URLBarView()
        urlBar.translatesAutoresizingMaskIntoConstraints = false
        urlBar.delegate = self
        view.addSubview(urlBar)
        
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webViewContainer.topAnchor.constraint(equalTo: safeArea.topAnchor),
            webViewContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webViewContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webViewContainer.bottomAnchor.constraint(equalTo: urlBar.topAnchor, constant: -4),
            
            progressView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            progressView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressView.heightAnchor.constraint(equalToConstant: 2),
            
            urlBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            urlBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            urlBar.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -4),
            urlBar.heightAnchor.constraint(equalToConstant: 52),
        ])
    }
    
    // MARK: - WebView Management
    private func attachWebView(_ webView: WKWebView) {
        webViewContainer.subviews.forEach { $0.removeFromSuperview() }
        snapshotOverlay = nil
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = MuseSettings.currentUserAgent
        webView.pageZoom = CGFloat(MuseSettings.pageZoom)
        addPullToRefresh(to: webView)
        webViewContainer.addSubview(webView)
        
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: webViewContainer.topAnchor),
            webView.leadingAnchor.constraint(equalTo: webViewContainer.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: webViewContainer.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: webViewContainer.bottomAnchor),
        ])
        
        observeWebView(webView)
    }
    
    private func addPullToRefresh(to webView: WKWebView) {
        guard webView.scrollView.refreshControl == nil else { return }
        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(self, action: #selector(handlePullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl
    }
    
    @objc private func handlePullToRefresh() {
        currentWebView?.reload()
    }
    
    private func observeWebView(_ webView: WKWebView) {
        progressObservation?.invalidate()
        titleObservation?.invalidate()
        urlObservation?.invalidate()
        
        progressObservation = webView.observe(\.estimatedProgress) { [weak self] wv, _ in
            let progress = Float(wv.estimatedProgress)
            self?.progressView.setProgress(progress, animated: true)
            self?.progressView.isHidden = progress >= 1.0
        }
        
        titleObservation = webView.observe(\.title) { [weak self] wv, _ in
            self?.urlBar.updateTitle(wv.title ?? "")
        }
        
        urlObservation = webView.observe(\.url) { [weak self] wv, _ in
            guard let url = wv.url else { return }
            self?.urlBar.updateURL(url)
            self?.urlBar.updateNavState(canGoBack: wv.canGoBack, canGoForward: wv.canGoForward)
        }
    }
    
    // MARK: - 快照占位（v7）
    
    /// 上次离开时保存的页面快照（Caches 目录，可再生，不备份）。
    private static var lastSnapshotURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("lastSnapshot.png")
    }
    
    /// 截取当前 web view 并保存为快照（仅非无痕标签页；失败时静默忽略）。
    private func saveSnapshotIfNeeded() {
        guard let tab = tabManager.activeTab, !tab.isIncognito,
              let webView = currentWebView else { return }
        webView.takeSnapshot(with: nil) { image, _ in
            guard let image = image, let data = image.pngData() else { return }
            try? data.write(to: Self.lastSnapshotURL, options: .atomic)
        }
    }
    
    /// 启动/恢复时，若存在上次的快照，在 web view 上方盖一层快照图占位。
    /// 只在 viewDidLoad 冷启动恢复后调用，此时当前标签页必定正在加载。
    private func showSnapshotOverlayIfNeeded() {
        guard let tab = tabManager.activeTab, !tab.isIncognito,
              let image = UIImage(contentsOfFile: Self.lastSnapshotURL.path) else { return }
        let overlay = UIImageView(image: image)
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.contentMode = .scaleAspectFill
        overlay.clipsToBounds = true
        overlay.isUserInteractionEnabled = false
        webViewContainer.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: webViewContainer.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: webViewContainer.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: webViewContainer.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: webViewContainer.bottomAnchor),
        ])
        snapshotOverlay = overlay
    }
    
    /// 页面加载完成（或失败）后，把快照占位淡出并移除。
    private func hideSnapshotOverlay() {
        guard let overlay = snapshotOverlay else { return }
        snapshotOverlay = nil
        UIView.animate(withDuration: 0.3, animations: {
            overlay.alpha = 0
        }, completion: { _ in
            overlay.removeFromSuperview()
        })
    }
    
    func navigate(to urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        let url: URL
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            guard let parsed = URL(string: trimmed) else { return }
            url = parsed
        } else if trimmed.contains(".") && !trimmed.contains(" ") {
            guard let parsed = URL(string: "https://\(trimmed)") else { return }
            url = parsed
        } else {
            let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            guard let parsed = URL(string: "https://www.google.com/search?q=\(query)") else { return }
            url = parsed
        }
        
        currentWebView?.load(URLRequest(url: url))
    }
    
    // MARK: - 首页与快捷入口
    
    /// 在当前标签页加载启动页（回到首页用）。
    func openStartPage() {
        if let webView = currentWebView {
            webView.load(URLRequest(url: MuseSettings.startPageURL))
        } else {
            tabManager.createTab(url: MuseSettings.startPageURL)
        }
    }
    
    /// 在当前标签页加载 Muse 首页（快捷操作与 URL Scheme 用）。
    func openMuseHome() {
        if let webView = currentWebView {
            webView.load(URLRequest(url: MuseSettings.museHomeURL))
        } else {
            tabManager.createTab(url: MuseSettings.museHomeURL)
        }
    }
    
    /// 新建标签页并加载 Muse 首页（快捷操作与 URL Scheme 用）。
    func openNewMuseTab() {
        tabManager.createTab(url: MuseSettings.museHomeURL)
    }
}

// MARK: - URLBarDelegate
extension BrowserViewController: URLBarDelegate {
    func urlBarDidTapBack() { currentWebView?.goBack() }
    func urlBarDidTapForward() { currentWebView?.goForward() }
    func urlBarDidTapReload() { currentWebView?.reload() }
    func urlBarDidSubmit(_ text: String) { navigate(to: text) }
    
    func urlBarDidTapTabs() {
        let tabSwitcher = TabSwitcherViewController(tabManager: tabManager)
        tabSwitcher.delegate = self
        tabSwitcher.modalPresentationStyle = .fullScreen
        present(tabSwitcher, animated: true)
    }
    
    func urlBarDidTapMenu() {
        let menu = MenuViewController()
        menu.delegate = self
        menu.isDesktopMode = MuseSettings.desktopMode
        menu.isBookmarked = currentWebView?.url != nil && bookmarkManager.isBookmarked(url: currentWebView!.url!.absoluteString)
        menu.modalPresentationStyle = .pageSheet
        if let sheet = menu.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(menu, animated: true)
    }
    
    func urlBarTabCount() -> Int { tabManager.tabs.count }
}

// MARK: - TabManagerDelegate
extension BrowserViewController: TabManagerDelegate {
    func tabManager(_ manager: TabManager, didActivateTab tab: WebViewTab) {
        attachWebView(tab.webView)
        if let url = tab.webView.url {
            urlBar.updateURL(url)
            urlBar.updateTitle(tab.webView.title ?? "")
        } else {
            urlBar.updateTitle("新标签页")
            urlBar.updateURL(nil)
        }
        urlBar.updateTabCount(manager.tabs.count)
        
        if adBlocker.isEnabled && !isMuseDomain(tab.webView.url) {
            adBlocker.injectBlockingRules(into: tab.webView)
        }
    }
    
    func tabManagerDidUpdateTabs(_ manager: TabManager) {
        urlBar.updateTabCount(manager.tabs.count)
        manager.saveTabs()
    }
}

// MARK: - TabSwitcherDelegate
extension BrowserViewController: TabSwitcherDelegate {
    func tabSwitcherDidSelectTab(at index: Int) {
        tabManager.switchToTab(at: index)
        dismiss(animated: true)
    }
    
    func tabSwitcherDidCloseTab(at index: Int) {
        tabManager.closeTab(at: index)
    }
    
    func tabSwitcherDidRequestNewTab() {
        tabManager.createTab()
        dismiss(animated: true)
    }
}

// MARK: - MenuDelegate
extension BrowserViewController: MenuDelegate {
    func menuDidSelectAction(_ action: MenuAction) {
        dismiss(animated: true) { [weak self] in
            guard let self = self else { return }
            switch action {
            case .goHome:
                self.openStartPage()
            case .bookmark:
                guard let url = self.currentWebView?.url?.absoluteString else { return }
                let title = self.currentWebView?.title ?? url
                if self.bookmarkManager.isBookmarked(url: url) {
                    self.bookmarkManager.removeBookmark(url: url)
                } else {
                    self.bookmarkManager.addBookmark(url: url, title: title)
                }
            case .share:
                guard let url = self.currentWebView?.url else { return }
                let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                vc.popoverPresentationController?.sourceView = self.view
                vc.popoverPresentationController?.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 0, height: 0)
                self.present(vc, animated: true)
            case .reload:
                self.currentWebView?.reload()
            case .findInPage:
                self.showFindInPage()
            case .readerMode:
                self.activateReaderMode()
            case .desktopSite:
                self.toggleDesktopMode()
            case .textSize:
                self.showTextSizeSheet()
            case .saveForLater:
                self.saveCurrentPageForLater()
            case .readingList:
                self.showReadingList()
            case .bookmarks:
                self.showBookmarks()
            case .history:
                self.showHistory()
            case .settings:
                self.showSettings()
            case .newIncognitoTab:
                self.tabManager.createTab(incognito: true)
            }
        }
    }
    
    private func showFindInPage() {
        let alert = UIAlertController(title: "页面内查找", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "搜索文字…" }
        alert.addAction(UIAlertAction(title: "查找", style: .default) { [weak self] _ in
            guard let text = alert.textFields?.first?.text, !text.isEmpty else { return }
            let js = "window.find('\(text.replacingOccurrences(of: "'", with: "\\'"))')"
            self?.currentWebView?.evaluateJavaScript(js)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }
    
    private func activateReaderMode() {
        currentWebView?.evaluateJavaScript(ReaderMode.injectionScript)
    }
    
    private func toggleDesktopMode() {
        guard let wv = currentWebView else { return }
        MuseSettings.desktopMode.toggle()
        wv.customUserAgent = MuseSettings.currentUserAgent
        wv.reload()
    }
    
    private func showTextSizeSheet() {
        let percent = Int(MuseSettings.pageZoom * 100)
        let sheet = UIAlertController(title: "文字大小（当前 \(percent)%）", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "减小文字", style: .default) { [weak self] _ in
            self?.adjustPageZoom(by: -0.1)
        })
        sheet.addAction(UIAlertAction(title: "增大文字", style: .default) { [weak self] _ in
            self?.adjustPageZoom(by: 0.1)
        })
        sheet.addAction(UIAlertAction(title: "恢复默认", style: .default) { [weak self] _ in
            self?.setPageZoom(1.0)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 60, width: 0, height: 0)
        present(sheet, animated: true)
    }
    
    private func adjustPageZoom(by delta: Double) {
        setPageZoom(MuseSettings.pageZoom + delta)
    }
    
    private func setPageZoom(_ zoom: Double) {
        let clamped = min(max(zoom, 0.8), 1.5)
        MuseSettings.pageZoom = clamped
        currentWebView?.pageZoom = CGFloat(clamped)
    }
    
    private func saveCurrentPageForLater() {
        guard let url = currentWebView?.url?.absoluteString else { return }
        let title = currentWebView?.title ?? url
        if readingListManager.contains(url: url) {
            showNotice(title: "已在稍后读中", message: "这一页已经保存过了")
            return
        }
        readingListManager.add(url: url, title: title)
        showNotice(title: "已保存", message: "已加入稍后读列表")
    }
    
    private func showNotice(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
    
    private func presentList(_ listVC: LinkListViewController) {
        listVC.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(dismissModal))
        let nav = UINavigationController(rootViewController: listVC)
        present(nav, animated: true)
    }
    
    private func openListURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        if let webView = currentWebView {
            webView.load(URLRequest(url: url))
        } else {
            tabManager.createTab(url: url)
        }
    }
    
    private func showBookmarks() {
        let items = bookmarkManager.bookmarks.map {
            LinkListViewController.Item(id: $0.id, title: $0.title, url: $0.url)
        }
        let vc = LinkListViewController(title: "书签", items: items, emptyText: "暂无书签", onSelect: { [weak self] item in
            self?.openListURL(item.url)
        }, onDelete: { [weak self] item in
            self?.bookmarkManager.removeBookmark(url: item.url)
        })
        presentList(vc)
    }
    
    private func showHistory() {
        let items = historyManager.entries.map {
            LinkListViewController.Item(id: $0.id, title: $0.title, url: $0.url)
        }
        let vc = LinkListViewController(title: "历史记录", items: items, emptyText: "暂无历史记录", onSelect: { [weak self] item in
            self?.openListURL(item.url)
        }, onDelete: { [weak self] item in
            self?.historyManager.removeEntry(id: item.id)
        })
        presentList(vc)
    }
    
    private func showReadingList() {
        let items = readingListManager.items.map {
            LinkListViewController.Item(id: $0.id, title: $0.title, url: $0.url)
        }
        let vc = LinkListViewController(title: "阅读列表", items: items, emptyText: "稍后读列表是空的", onSelect: { [weak self] item in
            self?.openListURL(item.url)
        }, onDelete: { [weak self] item in
            self?.readingListManager.remove(id: item.id)
        })
        presentList(vc)
    }
    
    private func showSettings() {
        let vc = SettingsViewController(historyManager: historyManager)
        vc.title = "设置"
        vc.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(dismissModal))
        let nav = UINavigationController(rootViewController: vc)
        present(nav, animated: true)
    }
    
    @objc private func dismissModal() {
        dismiss(animated: true)
    }
}

// MARK: - WKNavigationDelegate
extension BrowserViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        
        if adBlocker.isEnabled && adBlocker.shouldBlock(url: url.absoluteString) {
            decisionHandler(.cancel)
            return
        }
        
        decisionHandler(.allow)
    }
    
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.canShowMIMEType {
            decisionHandler(.allow)
        } else {
            decisionHandler(.download)
        }
    }
    
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.scrollView.refreshControl?.endRefreshing()
        guard let url = webView.url, !tabManager.activeTab!.isIncognito else { return }
        historyManager.addEntry(url: url.absoluteString, title: webView.title ?? "")
        
        if adBlocker.isEnabled && !isMuseDomain(url) {
            adBlocker.injectCSSBlocking(into: webView)
        }
        
        // v7 快照占位：当前可见标签页加载完成，撤掉占位并保存新快照。
        if webView == currentWebView {
            hideSnapshotOverlay()
            saveSnapshotIfNeeded()
        }
    }
    
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        webView.scrollView.refreshControl?.endRefreshing()
        // v7 快照占位：加载失败也撤掉占位，别让用户对着一张旧截图发呆。
        if webView == currentWebView {
            hideSnapshotOverlay()
        }
    }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        webView.scrollView.refreshControl?.endRefreshing()
        if webView == currentWebView {
            hideSnapshotOverlay()
        }
    }
}

// MARK: - WKDownloadDelegate
extension BrowserViewController: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let downloadsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        } catch {
            completionHandler(nil)
            return
        }
        var destination = downloadsDir.appendingPathComponent(suggestedFilename)
        var index = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            let base = (suggestedFilename as NSString).deletingPathExtension
            let ext = (suggestedFilename as NSString).pathExtension
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            destination = downloadsDir.appendingPathComponent(name)
            index += 1
        }
        downloadDestinations[ObjectIdentifier(download)] = destination
        completionHandler(destination)
    }
    
    func downloadDidFinish(_ download: WKDownload) {
        guard let destination = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let activityVC = UIActivityViewController(activityItems: [destination], applicationActivities: nil)
        activityVC.popoverPresentationController?.sourceView = view
        activityVC.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        var topViewController: UIViewController = self
        while let presented = topViewController.presentedViewController {
            topViewController = presented
        }
        topViewController.present(activityVC, animated: true)
    }
    
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadDestinations.removeValue(forKey: ObjectIdentifier(download))
        let alert = UIAlertController(title: "下载失败", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - WKUIDelegate
extension BrowserViewController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }
}
