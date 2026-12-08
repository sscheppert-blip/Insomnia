import AppKit
import SwiftUI

/// Rendert das Einstellungsfenster in Beispielzuständen als PNG für das README.
/// Aufruf: Insomnia.app/Contents/MacOS/Insomnia --render-screenshots docs/screenshots
///
/// Nutzt eine eigene, danach gelöschte UserDefaults-Domain und simulierte
/// Zustände – echte Einstellungen, Assertions und der Helfer bleiben unberührt.
enum ScreenshotRenderer {
    private struct Scene {
        let file: String
        let dark: Bool
        let active: Bool
        let helper: HelperState
    }

    private static let suite = "app.insomnia.screenshots"
    private static let contentSize = NSSize(width: 520, height: 800)
    private static let titleBarHeight: CGFloat = 28
    private static let margin: CGFloat = 40

    static func renderAll(to dir: URL) {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let scenes = [
            Scene(file: "aktiv.png", dark: true, active: true, helper: .active),
            Scene(file: "bereit.png", dark: false, active: false, helper: .idle),
            Scene(file: "akkuschutz.png", dark: true, active: true, helper: .paused("Akku bei 9 % (Grenze 10 %)")),
        ]

        for scene in scenes {
            guard let defaults = UserDefaults(suiteName: suite) else { continue }
            defaults.removePersistentDomain(forName: suite)
            let settings = AppSettings(defaults: defaults, suggestAbleton: false)
            settings.watchedApps = demoApps()
            let model = AppModel(settings: settings)
            model.applyDemoState(running: scene.active ? Array(settings.watchedApps.prefix(1)) : [],
                                 helper: scene.helper, loginItem: true)

            guard let content = renderContent(SettingsView(model: model).toggleStyle(ScreenshotSwitchStyle()), dark: scene.dark),
                  let png = frame(content, dark: scene.dark)
            else {
                print("Fehler beim Rendern von \(scene.file)")
                continue
            }
            let url = dir.appendingPathComponent(scene.file)
            try? png.write(to: url)
            print("geschrieben: \(url.path)")
        }
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// Beispiel-Apps: installierte DAWs, sonst neutrale Platzhalter.
    private static func demoApps() -> [WatchedApp] {
        let candidates = [
            ("com.ableton.live", "Ableton Live 12 Suite", "/Applications/Ableton Live 12 Suite.app"),
            ("com.bitwig.BitwigStudio", "Bitwig Studio", "/Applications/Bitwig Studio.app"),
        ]
        return candidates.map { WatchedApp(bundleID: $0.0, name: $0.1, path: $0.2) }
    }

    private static func renderContent<V: View>(_ view: V, dark: Bool) -> NSBitmapImageRep? {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: contentSize)

        // Titelfenster, damit es Key-Window wird und Schalter in Akzentfarbe erscheinen.
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.backgroundColor = .windowBackgroundColor
        window.alphaValue = 0          // unsichtbar, aber auf dem Bildschirm -> Retina-Auflösung
        window.ignoresMouseEvents = true
        window.contentView = hosting
        if let screen = NSScreen.main { window.setFrameOrigin(screen.frame.origin) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)

        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.orderOut(nil)
        return rep
    }

    /// Setzt den Inhalt in einen gezeichneten Fensterrahmen mit Titelleiste und Schatten.
    private static func frame(_ content: NSBitmapImageRep, dark: Bool) -> Data? {
        let scale = CGFloat(content.pixelsWide) / contentSize.width
        let windowSize = NSSize(width: contentSize.width, height: contentSize.height + titleBarHeight)
        let canvas = NSSize(width: windowSize.width + 2 * margin, height: windowSize.height + 2 * margin)

        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(canvas.width * scale),
                                         pixelsHigh: Int(canvas.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        rep.size = canvas

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        defer { NSGraphicsContext.restoreGraphicsState() }

        let windowRect = NSRect(x: margin, y: margin, width: windowSize.width, height: windowSize.height)
        let shape = NSBezierPath(roundedRect: windowRect, xRadius: 12, yRadius: 12)

        // Schatten
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.55 : 0.28)
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = NSSize(width: 0, height: -8)
        shadow.set()
        (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()

        // Inhalt
        let contentRect = NSRect(x: margin, y: margin, width: contentSize.width, height: contentSize.height)
        content.draw(in: contentRect, from: .zero, operation: .sourceOver, fraction: 1,
                     respectFlipped: true, hints: nil)

        // Titelleiste
        let titleRect = NSRect(x: margin, y: margin + contentSize.height, width: contentSize.width, height: titleBarHeight)
        (dark ? NSColor(white: 0.19, alpha: 1) : NSColor(white: 0.92, alpha: 1)).setFill()
        titleRect.fill()
        (dark ? NSColor(white: 0.08, alpha: 1) : NSColor(white: 0.78, alpha: 1)).setFill()
        NSRect(x: titleRect.minX, y: titleRect.minY, width: titleRect.width, height: 1).fill()

        let lights: [NSColor] = [
            NSColor(red: 1.00, green: 0.37, blue: 0.34, alpha: 1),
            NSColor(red: 1.00, green: 0.74, blue: 0.18, alpha: 1),
            NSColor(white: dark ? 0.35 : 0.80, alpha: 1),
        ]
        for (i, color) in lights.enumerated() {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: titleRect.minX + 13 + CGFloat(i) * 20,
                                        y: titleRect.midY - 6, width: 12, height: 12)).fill()
        }

        let title = NSAttributedString(string: "Insomnia", attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: dark ? NSColor(white: 0.85, alpha: 1) : NSColor(white: 0.25, alpha: 1),
        ])
        let size = title.size()
        title.draw(at: NSPoint(x: titleRect.midX - size.width / 2, y: titleRect.midY - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()

        // Feiner Rand
        (dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.15)).setStroke()
        shape.lineWidth = 1
        shape.stroke()

        return rep.representation(using: .png, properties: [:])
    }
}

/// Schalter im Aussehen eines aktiven Fensters – nur für die README-Screenshots,
/// weil sich der Systemschalter beim Offscreen-Rendern immer im inaktiven Grau zeichnet.
private struct ScreenshotSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? Color(nsColor: .controlAccentColor) : Color.primary.opacity(0.12))
                    .frame(width: 36, height: 17)
                Capsule()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.25), radius: 0.8, y: 0.5)
                    .frame(width: 22, height: 15)
                    .padding(.horizontal, 1)
            }
        }
    }
}
