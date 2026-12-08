import AppKit

/// Beobachtet über NSWorkspace, welche der überwachten Apps gerade laufen.
/// Ereignisgesteuert – kein Polling.
final class AppMonitor: ObservableObject {
    @Published private(set) var runningWatched: [WatchedApp] = []

    var watched: [WatchedApp] = [] {
        didSet { refresh() }
    }

    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
                // runningApplications wird teils minimal verzögert aktualisiert.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.refresh() }
            })
        }
    }

    deinit {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }

    func isRunning(_ app: WatchedApp) -> Bool {
        runningWatched.contains(app)
    }

    func refresh() {
        let running = Set(NSWorkspace.shared.runningApplications
            .filter { !$0.isTerminated }
            .compactMap(\.bundleIdentifier))
        let now = watched.filter { running.contains($0.bundleID) }
        if now != runningWatched { runningWatched = now }
    }
}
