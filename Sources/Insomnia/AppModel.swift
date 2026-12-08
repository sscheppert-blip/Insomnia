import AppKit
import Combine
import ServiceManagement
import UniformTypeIdentifiers

struct RunningCandidate: Identifiable {
    let app: WatchedApp
    var id: String { app.bundleID }
}

/// Verbindet Einstellungen, App-Erkennung, Assertions und Helfer.
final class AppModel: ObservableObject {
    let settings: AppSettings
    let monitor = AppMonitor()
    let helper = HelperClient()
    private let power = PowerAssertions()
    private let notifier = Notifier()

    @Published private(set) var helperState: HelperState = .unknown
    @Published private(set) var loginItemEnabled = false
    @Published private(set) var helperInstallRunning = false
    @Published var lastError: String?

    /// Wird aufgerufen, wenn sich Aktiv-Status oder Anzeige-Einstellungen ändern.
    var onChromeChange: (() -> Void)?

    private var cancellables: Set<AnyCancellable> = []
    private var lastActive: [WatchedApp] = []
    private var statusTimer: Timer?

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
    }

    /// Nur für den Screenshot-Modus: Zustand vorgeben, ohne echte Assertions/Helfer.
    func applyDemoState(running: [WatchedApp], helper: HelperState, loginItem: Bool) {
        monitor.simulate(running: running)
        helperState = helper
        loginItemEnabled = loginItem
    }

    var activeApps: [WatchedApp] { monitor.runningWatched }
    var isActive: Bool { !activeApps.isEmpty }
    var activeNames: String { activeApps.map(\.name).joined(separator: ", ") }

    func start() {
        monitor.watched = settings.watchedApps

        settings.$watchedApps
            .receive(on: DispatchQueue.main)
            .sink { [weak self] apps in self?.monitor.watched = apps }
            .store(in: &cancellables)

        monitor.$runningWatched
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)

        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)

        helper.onChange = { [weak self] state in self?.helperChanged(state) }

        if settings.notificationsEnabled { notifier.requestAuthorization() }
        refreshLoginItem()
        helper.refresh()
        update()
    }

    func shutdown() {
        power.update(active: false, keepDisplayAwake: false, reason: "")
        helper.setHold(false, minimumBattery: settings.minimumBattery)
    }

    // MARK: Kernlogik

    private func update() {
        let active = activeApps
        power.update(active: !active.isEmpty,
                     keepDisplayAwake: settings.keepDisplayAwake,
                     reason: "Insomnia: \(activeNames) läuft")
        helper.setHold(!active.isEmpty && settings.allowClamshell,
                       minimumBattery: settings.minimumBattery)

        if active != lastActive {
            announce(old: lastActive, new: active)
            lastActive = active
        }

        // Während ein Hold aktiv ist, Helfer-Status regelmäßig abfragen (Akku-/Hitzeschutz).
        if !active.isEmpty && settings.allowClamshell {
            if statusTimer == nil {
                statusTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
                    self?.helper.refresh()
                }
            }
        } else {
            statusTimer?.invalidate()
            statusTimer = nil
        }

        objectWillChange.send()
        onChromeChange?()
    }

    private var pendingActiveAnnouncement = false

    private func announce(old: [WatchedApp], new: [WatchedApp]) {
        guard settings.notificationsEnabled else { return }
        if old.isEmpty && !new.isEmpty {
            // Mit dem Zuklappen-Hinweis warten, bis der Helfer geantwortet hat.
            if settings.allowClamshell && (helperState == .unknown || helperState == .idle) {
                pendingActiveAnnouncement = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    self?.postActiveAnnouncement()
                }
            } else {
                postActiveAnnouncement(force: true)
            }
        } else if !old.isEmpty && new.isEmpty {
            pendingActiveAnnouncement = false
            notifier.post("Insomnia pausiert", "Keine überwachte App mehr geöffnet – normaler Ruhezustand.", id: "state")
        }
    }

    private func postActiveAnnouncement(force: Bool = false) {
        guard force || pendingActiveAnnouncement, isActive else { return }
        pendingActiveAnnouncement = false
        var body = "\(activeNames) läuft – der Mac schläft nicht ein."
        if settings.allowClamshell {
            switch helperState {
            case .active:
                body += " Zuklappen ist möglich."
            case .paused(let reason):
                body += " Zuklappen-Schutz pausiert: \(reason)."
            case .notInstalled, .outdated:
                body += " Achtung: Hintergrunddienst fehlt, Zuklappen führt zum Ruhezustand."
            case .idle, .unknown:
                body += " Zuklappen-Schutz wird noch eingerichtet."
            }
        }
        notifier.post("Insomnia aktiv", body, id: "state")
    }

    private func helperChanged(_ state: HelperState) {
        let previous = helperState
        helperState = state
        if pendingActiveAnnouncement && state != .unknown && state != .idle {
            postActiveAnnouncement()
        }
        if case .paused(let reason) = state, previous != state, settings.notificationsEnabled {
            notifier.post("Zuklappen-Schutz aufgehoben", "\(reason) – der Mac darf wieder schlafen.", id: "helper")
        }
        onChromeChange?()
    }

    // MARK: Apps verwalten

    func addAppsViaPanel() {
        let panel = NSOpenPanel()
        panel.title = "App auswählen, die den Mac wach halten soll"
        panel.prompt = "Hinzufügen"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        panel.urls.compactMap(WatchedApp.init(url:)).forEach(add)
    }

    func add(_ app: WatchedApp) {
        guard app.bundleID != InsomniaConstantsApp.bundleID,
              !settings.watchedApps.contains(where: { $0.bundleID == app.bundleID })
        else { return }
        settings.watchedApps.append(app)
    }

    func remove(_ app: WatchedApp) {
        settings.watchedApps.removeAll { $0.bundleID == app.bundleID }
    }

    /// Laufende, normale Apps, die noch nicht überwacht werden.
    func runningCandidates() -> [RunningCandidate] {
        let watchedIDs = Set(settings.watchedApps.map(\.bundleID))
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { running -> RunningCandidate? in
                guard let url = running.bundleURL,
                      let app = WatchedApp(url: url),
                      app.bundleID != InsomniaConstantsApp.bundleID,
                      !watchedIDs.contains(app.bundleID),
                      seen.insert(app.bundleID).inserted
                else { return nil }
                return RunningCandidate(app: app)
            }
            .sorted { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
    }

    // MARK: Anmeldeobjekt

    func refreshLoginItem() {
        loginItemEnabled = SMAppService.mainApp.status == .enabled
    }

    func setLoginItem(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            lastError = "Anmeldeobjekt: \(error.localizedDescription)"
        }
        refreshLoginItem()
    }

    func setNotifications(_ enabled: Bool) {
        settings.notificationsEnabled = enabled
        if enabled { notifier.requestAuthorization() }
    }

    // MARK: Helfer installieren / entfernen

    func installHelper() { runHelperScript("helper-install.sh",
        prompt: "Insomnia möchte einen kleinen Hintergrunddienst installieren, damit der Mac auch zugeklappt wach bleiben kann.") }

    func uninstallHelper() { runHelperScript("helper-uninstall.sh",
        prompt: "Insomnia möchte seinen Hintergrunddienst entfernen.") }

    private func runHelperScript(_ name: String, prompt: String) {
        guard let script = Bundle.main.url(forResource: name, withExtension: nil)?.path else {
            lastError = "\(name) nicht im App-Bundle gefunden."
            return
        }
        let bundlePath = Bundle.main.bundlePath
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        }
        let source = """
        do shell script "/bin/bash " & quoted form of "\(esc(script))" & " " & quoted form of "\(esc(bundlePath))" \
        with prompt "\(esc(prompt))" with administrator privileges
        """

        helperInstallRunning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            let errPipe = Pipe()
            p.standardError = errPipe
            p.standardOutput = FileHandle.nullDevice
            var message: String?
            do {
                try p.run()
                p.waitUntilExit()
                if p.terminationStatus != 0 {
                    let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    // -128 = vom Benutzer abgebrochen
                    if !err.contains("-128") { message = err.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
            } catch {
                message = error.localizedDescription
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                self.helperInstallRunning = false
                if let message, !message.isEmpty { self.lastError = message }
                self.helper.reconnect()
            }
        }
    }
}

enum InsomniaConstantsApp {
    static var bundleID: String { Bundle.main.bundleIdentifier ?? "app.insomnia.Insomnia" }
}
