import AppKit

let app = NSApplication.shared

if let index = CommandLine.arguments.firstIndex(of: "--render-screenshots") {
    // Erzeugt die README-Screenshots, ohne Einstellungen oder Energiezustand anzufassen.
    let dir = CommandLine.arguments.count > index + 1 ? CommandLine.arguments[index + 1] : "docs/screenshots"
    ScreenshotRenderer.renderAll(to: URL(fileURLWithPath: dir))
    exit(0)
}

let appDelegate = AppDelegate()
app.delegate = appDelegate
app.run()
