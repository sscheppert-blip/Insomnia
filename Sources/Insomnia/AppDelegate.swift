import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    private var window: NSWindow?
    private var statusItem: StatusItemController?
    private var launchedAsLoginItem = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            launchedAsLoginItem = true
        }
        NSApp.mainMenu = makeMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.onChromeChange = { [weak self] in self?.updateChrome() }
        model.start()
        updateChrome()
        if !launchedAsLoginItem {
            showWindow()
        }
    }

    /// Wird aufgerufen, wenn Insomnia erneut geöffnet wird (Spotlight, Finder, Dock).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Beenden, während eine überwachte App läuft, hebt den Schutz auf -> nachfragen.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.isActive else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Insomnia wirklich beenden?"
        alert.informativeText = "\(model.activeNames) läuft noch. Nach dem Beenden darf der Mac wieder in den Ruhezustand gehen – auch beim Zuklappen.\n\nUm nur das Fenster zu schließen, klicke auf „Nur Fenster schließen“. Insomnia passt dann im Hintergrund weiter auf."
        alert.addButton(withTitle: "Nur Fenster schließen")
        alert.addButton(withTitle: "Beenden")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            window?.close()
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
    }

    // MARK: Fenster

    func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 760),
                             styleMask: [.titled, .closable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Insomnia"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView(model: model))
            w.delegate = self
            w.center()
            window = w
        }
        model.refreshLoginItem()
        model.helper.refresh()
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { self.updateChrome() }
    }

    // MARK: Dock & Menüleiste

    private func updateChrome() {
        let settings = model.settings

        if settings.showMenuBarIcon {
            if statusItem == nil {
                statusItem = StatusItemController { [weak self] in self?.showWindow() }
            }
            statusItem?.update(active: model.isActive, names: model.activeNames)
        } else if let item = statusItem {
            item.remove()
            statusItem = nil
        }

        let windowVisible = window?.isVisible == true
        let wantDock = windowVisible || (settings.showDockIconWhenActive && model.isActive)
        let policy: NSApplication.ActivationPolicy = wantDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
        NSApp.dockTile.badgeLabel = model.isActive ? "zZ" : nil
    }

    // MARK: Hauptmenü (sichtbar, solange das Fenster offen ist)

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Über Insomnia",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Insomnia ausblenden", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Insomnia beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Fenster")
        windowMenu.addItem(withTitle: "Schließen", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Im Dock ablegen", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        return main
    }
}
