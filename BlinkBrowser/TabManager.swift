import WebKit

protocol TabManagerDelegate: AnyObject {
    func tabManager(_ manager: TabManager, didActivateTab tab: WebViewTab)
    func tabManagerDidUpdateTabs(_ manager: TabManager)
}

class TabManager {
    weak var delegate: TabManagerDelegate?
    private(set) var tabs: [WebViewTab] = []
    private(set) var activeIndex: Int = 0
    
    var activeTab: WebViewTab? {
        guard activeIndex >= 0 && activeIndex < tabs.count else { return nil }
        return tabs[activeIndex]
    }
    
    @discardableResult
    func createTab(url: URL? = nil, incognito: Bool = false) -> WebViewTab {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        
        if incognito {
            config.websiteDataStore = .nonPersistent()
        }
        
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        
        let tab = WebViewTab(webView: webView, isIncognito: incognito)
        tabs.append(tab)
        activeIndex = tabs.count - 1
        
        delegate?.tabManagerDidUpdateTabs(self)
        delegate?.tabManager(self, didActivateTab: tab)
        
        if let url = url {
            webView.load(URLRequest(url: url))
        }
        
        saveTabs()
        return tab
    }
    
    func switchToTab(at index: Int) {
        guard index >= 0 && index < tabs.count else { return }
        activeIndex = index
        delegate?.tabManager(self, didActivateTab: tabs[index])
        saveTabs()
    }
    
    func closeTab(at index: Int) {
        guard index >= 0 && index < tabs.count else { return }
        tabs[index].webView.stopLoading()
        tabs.remove(at: index)
        
        if tabs.isEmpty {
            createTab()
            return
        }
        
        if activeIndex >= tabs.count {
            activeIndex = tabs.count - 1
        }
        
        delegate?.tabManagerDidUpdateTabs(self)
        delegate?.tabManager(self, didActivateTab: tabs[activeIndex])
        saveTabs()
    }
    
    // MARK: - 标签页恢复
    
    /// 把非无痕标签页的 URL 和当前选中序号存到 UserDefaults（无痕标签页不保存）。
    func saveTabs() {
        let urls = tabs.filter { !$0.isIncognito }.compactMap { $0.webView.url?.absoluteString }
        UserDefaults.standard.set(urls, forKey: MuseSettings.savedTabsKey)
        UserDefaults.standard.set(activeIndex, forKey: MuseSettings.activeTabKey)
    }
    
    /// 启动时恢复上次保存的标签页；没有存档时返回 false，由调用方新建启动页标签页。
    @discardableResult
    func restoreTabs() -> Bool {
        guard let urls = UserDefaults.standard.stringArray(forKey: MuseSettings.savedTabsKey), !urls.isEmpty else {
            return false
        }
        let savedIndex = UserDefaults.standard.integer(forKey: MuseSettings.activeTabKey)
        for urlString in urls {
            if let url = URL(string: urlString) {
                createTab(url: url)
            } else {
                createTab()
            }
        }
        if savedIndex >= 0 && savedIndex < tabs.count {
            switchToTab(at: savedIndex)
        }
        return true
    }
}

class WebViewTab {
    let webView: WKWebView
    let isIncognito: Bool
    let id = UUID()
    
    init(webView: WKWebView, isIncognito: Bool = false) {
        self.webView = webView
        self.isIncognito = isIncognito
    }
    
    var title: String { webView.title ?? "新标签页" }
    var url: URL? { webView.url }
}
