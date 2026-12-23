"""prepare.py <SideStore>: lets the real app use its real network code on a simulator, where it normally
does nothing, and adds AutoRefreshCheck.swift. Only for the check: none of this is in the IPA."""
import pathlib
import sys

here = pathlib.Path(__file__).parent
root = pathlib.Path(sys.argv[1])


def edit(path, *changes):
    file = root / path
    text = file.read_text()
    for count, old, new in changes:
        assert text.count(old) == count, (path, old, text.count(old))
        text = text.replace(old, new)
    file.write_text(text)


edit("SideStore/Core/DeviceApi/EMProxyWrapper.swift",
     (2, "#if targetEnvironment(simulator)", "#if false"))
edit("SideStore/AppBootManager.swift",
     (1, "#if targetEnvironment(simulator)", "#if false"))

wrapper = root / "SideStore/Core/DeviceApi/MinimuxerWrapper.swift"
text = wrapper.read_text()
assert text.count("targetEnvironment(simulator)") == 27
wrapper.write_text(text.replace("#if !targetEnvironment(simulator)", "#if true")
                   .replace("#if targetEnvironment(simulator)", "#if false"))
edit("SideStore/Core/DeviceApi/MinimuxerWrapper.swift",
     (1, "isReady(withNetworkCheck: !isEnabled)",
      'isReady(withNetworkCheck: !isEnabled && !UserDefaults.standard.bool(forKey: "pretendWiFi"))'))

# Notifications: allowed without asking, and kept in the list, where the check finds them
edit("AltStore/AppDelegate.swift",
     (1, "        self.prepareForBackgroundFetch()\n", "        self.prepareForBackgroundFetch()\n        AutoRefreshCheck.start()\n"),
     (1, "options: [.alert, .badge, .sound])", "options: [.alert, .badge, .sound, .provisional])"),
     (1, "completionHandler([.banner, .sound])", "completionHandler([.banner, .list, .sound])"))

# A refresh that goes well can't happen here without an iPhone
refresh = "    private func refresh(_ apps: [InstalledApp]) async throws -> [String: Result<InstalledApp, Error>] {\n"
edit("SideStore/Core/Operations/StandaloneOperations/BackgroundRefreshAppsOperation.swift",
     (1, refresh, refresh + """\
        if UserDefaults.standard.bool(forKey: "pretendRefreshed") {
            return Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleIdentifier, .success($0)) })
        }
"""))

with (root / "AltStore/AppDelegate.swift").open("a") as file:
    file.write((here / "AutoRefreshCheck.swift").read_text())
