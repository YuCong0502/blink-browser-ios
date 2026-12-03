import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }
        let window = UIWindow(windowScene: windowScene)
        let browserVC = BrowserViewController()
        window.rootViewController = browserVC
        window.makeKeyAndVisible()
        self.window = window

        // 通过主屏幕快捷操作冷启动时，窗口已就绪后再执行。
        if let shortcutItem = connectionOptions.shortcutItem {
            handleShortcut(shortcutItem)
        }
    }

    // 通过 muse:// 链接打开应用时调用。
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let browserVC = window?.rootViewController as? BrowserViewController else { return }
        for context in URLContexts {
            let url = context.url
            guard url.scheme == "muse" else { continue }
            switch url.host {
            case "open":
                browserVC.openMuseHome()
            case "new-tab":
                browserVC.openNewMuseTab()
            default:
                break
            }
        }
    }

    // 通过主屏幕快捷操作打开应用时调用。
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        completionHandler(handleShortcut(shortcutItem))
    }

    @discardableResult
    private func handleShortcut(_ item: UIApplicationShortcutItem) -> Bool {
        guard let browserVC = window?.rootViewController as? BrowserViewController else { return false }
        switch item.type {
        case "muse://open":
            browserVC.openMuseHome()
            return true
        case "muse://new-tab":
            browserVC.openNewMuseTab()
            return true
        default:
            return false
        }
    }
}
