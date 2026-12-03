import AppIntents

/// 快捷指令与 Siri：打开 Muse。
/// 整个文件只在 iOS 16+ 可用；部署目标仍为 iOS 15.0，
/// 主应用 target 需用 -weak_framework AppIntents 弱链接该框架，
/// 否则应用在 iOS 15 设备上启动时会因找不到框架而闪退。
@available(iOS 16.0, *)
struct OpenMuseIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 Muse"
    static var description = IntentDescription("打开 Muse，开始聊天")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

@available(iOS 16.0, *)
struct MuseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenMuseIntent(),
            phrases: [AppShortcutPhrase("打开${applicationName}"), AppShortcutPhrase("用${applicationName}聊天")],
            shortTitle: "打开 Muse",
            systemImageName: "message"
        )
    }
}
