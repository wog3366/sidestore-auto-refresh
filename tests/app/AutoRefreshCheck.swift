
// MARK: - tests/app: added by prepare.py

import AppIntents

/// Runs the shortcut's action "Refresh All Apps": right after the launch with "-refreshAtLaunch <number>", then
/// each time a file called "refresh", with a number in it, appears in the Documents folder. The answers go to
/// auto-refresh.txt there, with their numbers, and 2 seconds later the notifications that SideStore has shown.
/// "-notify YES" asks for a notification at the end, like the widget, and like the action itself after 27 seconds.
/// With "-showSettings YES" it only shows the end of Settings, for a picture of the version there.
enum AutoRefreshCheck {
    static func start() {
        if UserDefaults.standard.bool(forKey: "showSettings") {
            Task { await showSettings() }
            return
        }
        Task.detached {
            if let number = UserDefaults.standard.string(forKey: "refreshAtLaunch") { refresh(number) }
            let trigger = FileManager.default.documentsDirectory.appendingPathComponent("refresh")
            while true {
                if let number = try? String(contentsOf: trigger, encoding: .utf8) {
                    try? FileManager.default.removeItem(at: trigger)
                    refresh(number.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    /// Each one on its own, as when the shortcut runs again while the last action still hangs
    private static func refresh(_ number: String) {
        Task.detached { await answer(number) }
    }

    private static func answer(_ number: String) async {
        guard #available(iOS 17.0, *) else { return }
        let intent = RefreshAllAppsIntent(presentsNotifications: UserDefaults.standard.bool(forKey: "notify"))
        let start = Date()
        var outcome: String
        do {
            outcome = "result: " + String(describing: try await intent.perform())
        } catch {
            outcome = "error: " + error.localizedDescription
        }
        write(number + String(format: " | %.1f s | ", Date().timeIntervalSince(start)) + outcome)

        try? await Task.sleep(nanoseconds: 2_000_000_000)
        let center = UNUserNotificationCenter.current()
        let shown = await center.deliveredNotifications().map(\.request.content)
            .map { [$0.title, $0.body].filter { !$0.isEmpty }.joined(separator: ": ") }
        center.removeAllDeliveredNotifications()
        write(number + " | shown | " + (shown.isEmpty ? "nothing" : shown.joined(separator: " / ")))
    }

    private static let lock = NSLock()

    private static func write(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        let file = FileManager.default.documentsDirectory.appendingPathComponent("auto-refresh.txt")
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data((line.replacingOccurrences(of: "\n", with: " ") + "\n").utf8))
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
