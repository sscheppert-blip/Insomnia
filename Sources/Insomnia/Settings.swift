import AppKit
import Combine

struct WatchedApp: Codable, Identifiable, Hashable {
    var bundleID: String
    var name: String
    var path: String
    var id: String { bundleID }

    init(bundleID: String, name: String, path: String) {
        self.bundleID = bundleID
        self.name = name
        self.path = path
    }

    /// Liest Name und Bundle-ID aus einem .app-Bundle.
    init?(url: URL) {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        var name = FileManager.default.displayName(atPath: url.path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        self.init(bundleID: id, name: name, path: url.path)
    }

    var icon: NSImage {
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 32, height: 32)
        return image
    }
}

/// Alle Einstellungen, in UserDefaults gespeichert.
final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published var watchedApps: [WatchedApp] {
        didSet {
            if let data = try? JSONEncoder().encode(watchedApps) {
                defaults.set(data, forKey: Keys.watchedApps)
            }
        }
    }
    @Published var keepDisplayAwake: Bool { didSet { defaults.set(keepDisplayAwake, forKey: Keys.keepDisplayAwake) } }
    @Published var allowClamshell: Bool { didSet { defaults.set(allowClamshell, forKey: Keys.allowClamshell) } }
    @Published var minimumBattery: Int { didSet { defaults.set(minimumBattery, forKey: Keys.minimumBattery) } }
    @Published var notificationsEnabled: Bool { didSet { defaults.set(notificationsEnabled, forKey: Keys.notifications) } }
    @Published var showMenuBarIcon: Bool { didSet { defaults.set(showMenuBarIcon, forKey: Keys.menuBar) } }
    @Published var showDockIconWhenActive: Bool { didSet { defaults.set(showDockIconWhenActive, forKey: Keys.dockWhenActive) } }

    private enum Keys {
        static let watchedApps = "watchedApps"
        static let keepDisplayAwake = "keepDisplayAwake"
        static let allowClamshell = "allowClamshell"
        static let minimumBattery = "minimumBattery"
        static let notifications = "notificationsEnabled"
        static let menuBar = "showMenuBarIcon"
        static let dockWhenActive = "showDockIconWhenActive"
        static let didSetup = "didInitialSetup"
    }

    init(defaults: UserDefaults = .standard, suggestAbleton: Bool = true) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.keepDisplayAwake: false,
            Keys.allowClamshell: true,
            Keys.minimumBattery: 10,
            Keys.notifications: true,
            Keys.menuBar: false,
            Keys.dockWhenActive: true,
        ])

        if let data = defaults.data(forKey: Keys.watchedApps),
           let apps = try? JSONDecoder().decode([WatchedApp].self, from: data) {
            watchedApps = apps
        } else {
            watchedApps = []
        }
        keepDisplayAwake = defaults.bool(forKey: Keys.keepDisplayAwake)
        allowClamshell = defaults.bool(forKey: Keys.allowClamshell)
        minimumBattery = defaults.integer(forKey: Keys.minimumBattery)
        notificationsEnabled = defaults.bool(forKey: Keys.notifications)
        showMenuBarIcon = defaults.bool(forKey: Keys.menuBar)
        showDockIconWhenActive = defaults.bool(forKey: Keys.dockWhenActive)

        if !defaults.bool(forKey: Keys.didSetup) {
            defaults.set(true, forKey: Keys.didSetup)
            if suggestAbleton && watchedApps.isEmpty { watchedApps = Self.findAbleton() }
        }
    }

    /// Beim ersten Start: installierte Ableton-Live-Versionen vorschlagen.
    private static func findAbleton() -> [WatchedApp] {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: URL(fileURLWithPath: "/Applications"),
                                                includingPropertiesForKeys: nil)) ?? []
        var result: [WatchedApp] = []
        for url in urls where url.pathExtension == "app" && url.lastPathComponent.hasPrefix("Ableton Live") {
            if let app = WatchedApp(url: url), !result.contains(where: { $0.bundleID == app.bundleID }) {
                result.append(app)
            }
        }
        return result
    }
}
