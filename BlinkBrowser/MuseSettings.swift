import Foundation
import UIKit

/// 集中管理 Muse 套壳浏览器的用户设置与 UserDefaults 键名。
enum MuseSettings {
    static let startPageKey = "muse_start_page"
    static let defaultStartPage = "https://muse.ai"
    static let desktopModeKey = "muse_desktop_mode"
    static let pageZoomKey = "muse_page_zoom"
    static let savedTabsKey = "muse_saved_tabs"
    static let activeTabKey = "muse_active_tab"
    static let readingListKey = "muse_reading_list"

    /// 桌面版浏览器 UA（与原来 toggleDesktopMode 里用的一致）。
    static let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    /// 手机版 Safari UA（iPhone）：只在 iPad 上用，iPad 原生 UA 是桌面版，会拿到在老 WebKit 上跑不起来的桌面版页面，所以手机模式固定用这个 iPhone UA。
    static let mobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"

    /// 当前生效的 UA：桌面模式用桌面版 Chrome UA；手机模式下只有 iPad 才固定用 iPhone UA，iPhone 返回 nil 走原生 UA（v5 修复：固定 16.0 UA 会替换掉 iPhone 自己的 UA，可能让网站走降级逻辑）。
    static var currentUserAgent: String? {
        if desktopMode { return desktopUserAgent }
        return UIDevice.current.userInterfaceIdiom == .pad ? mobileUserAgent : nil
    }

    /// Muse 首页（快捷操作与 URL Scheme 固定打开它）。
    static let museHomeURL = URL(string: "https://muse.ai")!

    /// 当前启动页字符串。
    static var startPageString: String {
        UserDefaults.standard.string(forKey: startPageKey) ?? defaultStartPage
    }

    /// 当前启动页 URL（解析失败时回落到默认启动页）。
    static var startPageURL: URL {
        URL(string: startPageString) ?? museHomeURL
    }

    /// 保存用户输入的启动页：空输入恢复默认；缺少协议头时自动补 https://。
    static func setStartPage(_ raw: String) {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            value = defaultStartPage
        }
        let lower = value.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            value = "https://" + value
        }
        UserDefaults.standard.set(value, forKey: startPageKey)
    }

    /// 是否使用桌面版 UA（默认 false：手机模式下 iPhone 用原生 UA，iPad 用固定 iPhone UA，见 currentUserAgent；v4 修复 iPad 桌面版问题，v5 修复 iPhone 不再被固定 UA 替换）。
    static var desktopMode: Bool {
        get { UserDefaults.standard.object(forKey: desktopModeKey) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: desktopModeKey) }
    }

    /// 网页文字缩放（默认 1.0，范围 0.8～1.5）。
    static var pageZoom: Double {
        get { UserDefaults.standard.object(forKey: pageZoomKey) as? Double ?? 1.0 }
        set { UserDefaults.standard.set(newValue, forKey: pageZoomKey) }
    }
}
