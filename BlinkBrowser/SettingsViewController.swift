import UIKit
import WebKit

/// 设置页：启动页、清除浏览数据。
class SettingsViewController: UITableViewController {
    private let historyManager: HistoryManager

    init(historyManager: HistoryManager) {
        self.historyManager = historyManager
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Table view data source

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "启动页" : "清除数据"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = UITableViewCell(style: .value1, reuseIdentifier: "StartPageCell")
            cell.textLabel?.text = "启动页"
            cell.detailTextLabel?.text = MuseSettings.startPageString
            cell.accessoryType = .disclosureIndicator
            return cell
        }
        let cell = UITableViewCell(style: .default, reuseIdentifier: "ClearDataCell")
        cell.textLabel?.text = "清除浏览数据…"
        cell.textLabel?.textColor = .systemRed
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            showEditStartPage()
        } else {
            showClearDataSheet()
        }
    }

    // MARK: - 启动页

    private func showEditStartPage() {
        let alert = UIAlertController(title: "启动页", message: "每次启动和回到首页时打开的网址", preferredStyle: .alert)
        alert.addTextField { textField in
            textField.text = MuseSettings.startPageString
            textField.placeholder = "https://muse.ai"
            textField.keyboardType = .URL
            textField.autocapitalizationType = .none
            textField.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self] _ in
            guard let text = alert.textFields?.first?.text else { return }
            MuseSettings.setStartPage(text)
            self?.tableView.reloadRows(at: [IndexPath(row: 0, section: 0)], with: .none)
        })
        alert.addAction(UIAlertAction(title: "恢复默认", style: .default) { [weak self] _ in
            MuseSettings.setStartPage(MuseSettings.defaultStartPage)
            self?.tableView.reloadRows(at: [IndexPath(row: 0, section: 0)], with: .none)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - 清除数据

    private func showClearDataSheet() {
        let sheet = UIAlertController(title: "清除浏览数据", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "清除历史记录", style: .destructive) { [weak self] _ in
            self?.historyManager.clear()
            self?.showClearedNotice("历史记录已清除")
        })
        sheet.addAction(UIAlertAction(title: "清除 Cookie 与缓存", style: .destructive) { [weak self] _ in
            self?.clearCookiesAndCache {
                self?.showClearedNotice("Cookie 与缓存已清除")
            }
        })
        sheet.addAction(UIAlertAction(title: "全部清除", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.historyManager.clear()
            self.clearCookiesAndCache {
                self.showClearedNotice("历史记录、Cookie 与缓存已全部清除")
            }
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        present(sheet, animated: true)
    }

    private func clearCookiesAndCache(completion: @escaping () -> Void) {
        WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: Date.distantPast
        ) {
            DispatchQueue.main.async(execute: completion)
        }
    }

    private func showClearedNotice(_ message: String) {
        let alert = UIAlertController(title: "已清除", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }
}
