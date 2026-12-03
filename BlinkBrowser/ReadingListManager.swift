import Foundation

/// 稍后读列表：把网页标题和链接存到 UserDefaults（与 BookmarkManager 同一风格）。
class ReadingListManager {
    private let key = MuseSettings.readingListKey

    struct Item: Codable {
        let id: String
        let url: String
        let title: String
        let createdAt: Date
    }

    var items: [Item] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([Item].self, from: data) else { return [] }
        return list
    }

    func add(url: String, title: String) {
        var list = items
        guard !list.contains(where: { $0.url == url }) else { return }
        list.insert(Item(id: UUID().uuidString, url: url, title: title, createdAt: Date()), at: 0)
        if list.count > 500 { list = Array(list.prefix(500)) }
        save(list)
    }

    func remove(id: String) {
        var list = items
        list.removeAll { $0.id == id }
        save(list)
    }

    func contains(url: String) -> Bool {
        items.contains { $0.url == url }
    }

    private func save(_ list: [Item]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
