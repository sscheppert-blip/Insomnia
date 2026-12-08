import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var monitor: AppMonitor

    init(model: AppModel) {
        self.model = model
        self.settings = model.settings
        self.monitor = model.monitor
    }

    var body: some View {
        VStack(spacing: 0) {
            StatusHeader(model: model)
            Divider()
            Form {
                appsSection
                behaviourSection
                displaySection
            }
            .formStyle(.grouped)
            Divider()
            footer
        }
        .frame(width: 520, height: 760)
        .alert("Hinweis", isPresented: Binding(get: { model.lastError != nil },
                                              set: { if !$0 { model.lastError = nil } })) {
            Button("OK") { model.lastError = nil }
        } message: {
            Text(model.lastError ?? "")
        }
    }

    // MARK: Abschnitte

    private var appsSection: some View {
        Section {
            if settings.watchedApps.isEmpty {
                Text("Noch keine App ausgewählt.")
                    .foregroundStyle(.secondary)
            }
            ForEach(settings.watchedApps) { app in
                HStack(spacing: 10) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .frame(width: 22, height: 22)
                    Text(app.name)
                    Spacer()
                    if monitor.isRunning(app) {
                        Label("läuft", systemImage: "circle.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    Button {
                        model.remove(app)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("\(app.name) entfernen")
                }
            }
            HStack {
                Button("App auswählen …") { model.addAppsViaPanel() }
                Menu("Laufende App hinzufügen") {
                    let candidates = model.runningCandidates()
                    if candidates.isEmpty {
                        Text("Keine weiteren Apps geöffnet")
                    }
                    ForEach(candidates) { candidate in
                        Button {
                            model.add(candidate.app)
                        } label: {
                            Label {
                                Text(candidate.app.name)
                            } icon: {
                                Image(nsImage: candidate.app.icon)
                            }
                        }
                    }
                }
                .fixedSize()
            }
        } header: {
            Text("Diese Apps halten den Mac wach")
        }
    }

    private var behaviourSection: some View {
        Section {
            Toggle("Display nicht ausschalten", isOn: $settings.keepDisplayAwake)
            Toggle(isOn: $settings.allowClamshell) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Zuklappen ohne Ruhezustand")
                    Text("Auch im Akkubetrieb und ohne externen Monitor.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if settings.allowClamshell {
                Stepper(value: $settings.minimumBattery, in: 5...50, step: 5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Akku-Schutz: unter \(settings.minimumBattery) % doch schlafen")
                        Text("Auch bei Überhitzung darf der Mac wieder schlafen.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                HelperRow(model: model)
            }
        } header: {
            Text("Während eine dieser Apps läuft")
        }
    }

    private var displaySection: some View {
        Section {
            Toggle("Mitteilung bei Start und Ende",
                   isOn: Binding(get: { settings.notificationsEnabled }, set: { model.setNotifications($0) }))
            Toggle("Dock-Symbol, solange aktiv", isOn: $settings.showDockIconWhenActive)
            Toggle("Symbol in der Menüleiste", isOn: $settings.showMenuBarIcon)
            Toggle("Bei Anmeldung automatisch starten",
                   isOn: Binding(get: { model.loginItemEnabled }, set: { model.setLoginItem($0) }))
        } header: {
            Text("Anzeige")
        }
    }

    private var footer: some View {
        HStack(alignment: .center) {
            Text("Fenster schließen: Insomnia läuft im Hintergrund weiter.\nErneut öffnen über Spotlight oder den Programme-Ordner.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Fenster schließen") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut(.defaultAction)
            Button("Insomnia beenden") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - Statuskopf

struct StatusHeader: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: model.isActive ? "moon.zzz.fill" : "moon")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(model.isActive ? Color.indigo : Color.secondary)
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.isActive ? "Aktiv" : "Bereit")
                    .font(.title2.weight(.semibold))
                Text(model.isActive
                     ? "\(model.activeNames) läuft – der Mac schläft nicht ein."
                     : "Keine überwachte App geöffnet – normaler Ruhezustand.")
                    .foregroundStyle(.secondary)
                if model.isActive && model.settings.allowClamshell {
                    clamshellLine
                        .font(.callout)
                }
            }
            Spacer()
        }
        .padding(20)
    }

    @ViewBuilder
    private var clamshellLine: some View {
        switch model.helperState {
        case .active:
            Label("Zuklappen möglich", systemImage: "laptopcomputer")
                .foregroundStyle(.green)
        case .paused(let reason):
            Label("Zuklappen-Schutz pausiert: \(reason)", systemImage: "battery.25")
                .foregroundStyle(.orange)
        case .notInstalled, .outdated:
            Label("Helfer fehlt – Zuklappen führt zum Ruhezustand", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        case .idle, .unknown:
            Label("Zuklappen wird vorbereitet …", systemImage: "laptopcomputer")
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Helfer-Zeile

struct HelperRow: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack {
            switch model.helperState {
            case .notInstalled, .unknown:
                Label("Hintergrunddienst nicht installiert", systemImage: "xmark.shield")
                    .foregroundStyle(.orange)
                Spacer()
                Button("Installieren …") { model.installHelper() }
            case .outdated(let v):
                Label("Hintergrunddienst veraltet (v\(v))", systemImage: "arrow.triangle.2.circlepath")
                    .foregroundStyle(.orange)
                Spacer()
                Button("Aktualisieren …") { model.installHelper() }
            default:
                Label("Hintergrunddienst installiert", systemImage: "checkmark.shield")
                    .foregroundStyle(.green)
                Spacer()
                Button("Entfernen …") { model.uninstallHelper() }
            }
        }
        .disabled(model.helperInstallRunning)
    }
}
