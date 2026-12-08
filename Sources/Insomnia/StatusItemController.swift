import AppKit

/// Optionales Menüleisten-Symbol (standardmäßig aus).
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let openSettings: () -> Void

    init(openSettings: @escaping () -> Void) {
        self.openSettings = openSettings
        super.init()

        let menu = NSMenu()
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Einstellungen …", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: "Insomnia beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
    }

    func update(active: Bool, names: String) {
        let symbol = active ? "moon.zzz.fill" : "moon"
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Insomnia")
        statusLine.title = active ? "Aktiv: \(names)" : "Bereit – keine überwachte App offen"
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(item)
    }

    @objc private func showSettings() {
        openSettings()
    }
}
