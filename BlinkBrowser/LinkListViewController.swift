import UIKit

/// 通用链接列表（书签、历史记录、阅读列表共用）：点一行打开链接，左滑删除。
class LinkListViewController: UITableViewController {
    struct Item {
        let id: String
        let title: String
        let url: String
    }

    private var items: [Item]
    private let emptyText: String
    private let onSelect: (Item) -> Void
    private let onDelete: ((Item) -> Void)?

    init(title: String, items: [Item], emptyText: String, onSelect: @escaping (Item) -> Void, onDelete: ((Item) -> Void)? = nil) {
        self.items = items
        self.emptyText = emptyText
        self.onSelect = onSelect
        self.onDelete = onDelete
        super.init(style: .insetGrouped)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        updateEmptyState()
    }

    private func updateEmptyState() {
        if items.isEmpty {
            let label = UILabel()
            label.text = emptyText
            label.textColor = .secondaryLabel
            label.textAlignment = .center
            tableView.backgroundView = label
        } else {
            tableView.backgroundView = nil
        }
    }

    // MARK: - Table view data source

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "LinkCell") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "LinkCell")
        let item = items[indexPath.row]
        cell.textLabel?.text = item.title.isEmpty ? item.url : item.title
        cell.detailTextLabel?.text = item.url
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelect(items[indexPath.row])
        dismiss(animated: true)
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        onDelete != nil
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, let onDelete = onDelete else { return }
        let item = items[indexPath.row]
        onDelete(item)
        items.remove(at: indexPath.row)
        tableView.deleteRows(at: [indexPath], with: .automatic)
        updateEmptyState()
    }
}
