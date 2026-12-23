
// MARK: - tests/app: added by prepare.py

import AppIntents

/// Runs the shortcut's action "Refresh All Apps": right after the launch with "-refreshAtLaunch YES", then
/// each time a file called "refresh" appears in the Documents folder. With "-showSettings YES" it only shows
/// the end of Settings, for a picture of the version there.
enum AutoRefreshCheck {
    static func start() {
        if UserDefaults.standard.bool(forKey: "showSettings") {
            Task { await showSettings() }
            return
        }
        Task.detached {
            if UserDefaults.standard.bool(forKey: "refreshAtLaunch") { await refresh() }
            let trigger = FileManager.default.documentsDirectory.appendingPathComponent("refresh")
            while true {
                if (try? FileManager.default.removeItem(at: trigger)) != nil { await refresh() }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    private static func refresh() async {
        guard #available(iOS 17.0, *) else { return }
        let start = Date()
        var outcome: String
        do {
            outcome = "result: " + String(describing: try await RefreshAllAppsIntent().perform())
        } catch {
            outcome = "error: " + error.localizedDescription
        }
        outcome = outcome.replacingOccurrences(of: "\n", with: " ")
        let line = String(format: "%.1f s | ", Date().timeIntervalSince(start)) + outcome + "\n"
        let file = FileManager.default.documentsDirectory.appendingPathComponent("auto-refresh.txt")
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(line.utf8))
        try? handle.close()
    }

    @MainActor private static func showSettings() async {
        try? await Task.sleep(nanoseconds: 5_000_000_000)
        let window = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first
        guard let tabs = find(UITabBarController.self, in: window?.rootViewController) else { return }
        tabs.selectedIndex = (tabs.viewControllers?.count ?? 1) - 1
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard let table = find(UITableViewController.self, in: tabs.selectedViewController)?.tableView else { return }
        table.contentOffset.y = table.contentSize.height + table.adjustedContentInset.bottom - table.bounds.height
    }

    @MainActor private static func find<T: UIViewController>(_ type: T.Type, in controller: UIViewController?) -> T? {
        guard let controller else { return nil }
        if let found = controller as? T { return found }
        for child in controller.children {
            if let found = find(type, in: child) { return found }
        }
        return find(type, in: controller.presentedViewController)
    }
}
