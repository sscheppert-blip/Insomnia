// insomniad – kleiner Root-Helfer für Insomnia.
//
// Kann genau eine Sache: `pmset -a disablesleep 1/0` setzen, damit der Mac
// auch zugeklappt und im Akkubetrieb nicht einschläft.
//
// Schutzmechanismen:
//  - Beim Start (also auch nach jedem Neustart) wird disablesleep auf 0 gesetzt.
//  - Ein Hold gilt nur, solange die XPC-Verbindung der App besteht
//    (App beendet / abgestürzt -> sofort zurück auf 0).
//  - Akku unter dem Schwellwert -> Ruhezustand wird wieder erlaubt
//    (erst bei Schwellwert + 5 % oder Netzteil wieder blockiert).
//  - Mac zu heiß (thermalState serious/critical) -> Ruhezustand erlaubt.
//  - SIGTERM/SIGINT/SIGHUP (z. B. Deinstallation) -> zurück auf 0.

import Foundation
import IOKit.ps
import InsomniaShared
import os

let log = Logger(subsystem: InsomniaConstants.helperLabel, category: "helper")

// MARK: - Akku

struct BatteryInfo {
    let onBattery: Bool
    let percent: Int
}

func readBattery() -> BatteryInfo? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    else { return nil }

    for source in list {
        guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
              (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType
        else { continue }
        let current = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
        let max = desc[kIOPSMaxCapacityKey] as? Int ?? 100
        let state = desc[kIOPSPowerSourceStateKey] as? String
        let percent = max > 0 ? current * 100 / max : 0
        return BatteryInfo(onBattery: state == kIOPSBatteryPowerValue, percent: percent)
    }
    return nil // kein Akku (Desktop-Mac)
}

// MARK: - Steuerung

final class SleepController {
    private let queue = DispatchQueue(label: "app.insomnia.helper.controller")
    private var holds: [UUID: Int] = [:]          // Verbindung -> Akku-Schwellwert
    private var applied: Bool?                     // zuletzt gesetzter disablesleep-Wert
    private var pausedReason = ""
    private var batteryLockout = false
    private var timer: DispatchSourceTimer?
    private var signalSources: [DispatchSourceSignal] = []
    private var thermalObserver: NSObjectProtocol?

    func start() {
        queue.sync { setSleepDisabled(false, force: true) }

        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 15, repeating: 15)
        t.setEventHandler { [weak self] in self?.evaluate() }
        t.resume()
        timer = t

        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: queue)
            src.setEventHandler { [weak self] in
                log.info("Signal \(sig) – Ruhezustand wird wieder erlaubt, Helfer endet.")
                self?.setSleepDisabled(false, force: true)
                exit(0)
            }
            src.resume()
            signalSources.append(src)
        }

        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil
        ) { [weak self] _ in
            self?.queue.async { self?.evaluate() }
        }
    }

    func setHold(_ id: UUID, hold: Bool, minimumBattery: Int, reply: @escaping (Bool, String) -> Void) {
        queue.async {
            if hold {
                self.holds[id] = min(max(minimumBattery, 5), 80)
            } else {
                self.holds.removeValue(forKey: id)
            }
            self.evaluate()
            reply(self.applied == true, self.pausedReason)
        }
    }

    func removeHold(_ id: UUID) {
        queue.async {
            guard self.holds.removeValue(forKey: id) != nil else { return }
            log.info("Verbindung beendet – Hold entfernt.")
            self.evaluate()
        }
    }

    func status(reply: @escaping (Int, Bool, String) -> Void) {
        queue.async {
            reply(InsomniaConstants.helperVersion, self.applied == true, self.pausedReason)
        }
    }

    private func evaluate() {
        dispatchPrecondition(condition: .onQueue(queue))

        guard !holds.isEmpty else {
            batteryLockout = false
            pausedReason = ""
            setSleepDisabled(false)
            return
        }

        let threshold = holds.values.max() ?? 10
        var reason = ""

        if let battery = readBattery(), battery.onBattery {
            if battery.percent <= threshold {
                batteryLockout = true
            } else if battery.percent >= threshold + 5 {
                batteryLockout = false
            }
            if batteryLockout {
                reason = "Akku bei \(battery.percent) % (Grenze \(threshold) %)"
            }
        } else {
            batteryLockout = false
        }

        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical:
            if reason.isEmpty { reason = "Mac ist zu warm" }
        default:
            break
        }

        if reason != pausedReason, !reason.isEmpty {
            log.info("Pausiert: \(reason, privacy: .public)")
        }
        pausedReason = reason
        setSleepDisabled(reason.isEmpty)
    }

    private func setSleepDisabled(_ disabled: Bool, force: Bool = false) {
        guard force || applied != disabled else { return }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["-a", "disablesleep", disabled ? "1" : "0"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            if p.terminationStatus == 0 {
                applied = disabled
                log.info("disablesleep = \(disabled ? 1 : 0)")
            } else {
                log.error("pmset fehlgeschlagen (Status \(p.terminationStatus))")
            }
        } catch {
            log.error("pmset nicht ausführbar: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - XPC

final class HelperSession: NSObject, InsomniaHelperProtocol {
    let id = UUID()
    let controller: SleepController

    init(controller: SleepController) {
        self.controller = controller
    }

    func setClamshellHold(_ hold: Bool, minimumBattery: Int, withReply reply: @escaping (Bool, String) -> Void) {
        controller.setHold(id, hold: hold, minimumBattery: minimumBattery, reply: reply)
    }

    func getStatus(withReply reply: @escaping (Int, Bool, String) -> Void) {
        controller.status(reply: reply)
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    let controller: SleepController

    init(controller: SleepController) {
        self.controller = controller
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let session = HelperSession(controller: controller)
        let id = session.id
        connection.exportedInterface = NSXPCInterface(with: InsomniaHelperProtocol.self)
        connection.exportedObject = session
        connection.invalidationHandler = { [controller] in controller.removeHold(id) }
        connection.interruptionHandler = { [controller] in controller.removeHold(id) }
        connection.resume()
        return true
    }
}

// MARK: - Start

let controller = SleepController()
controller.start()

let delegate = ListenerDelegate(controller: controller)
let listener = NSXPCListener(machServiceName: InsomniaConstants.helperLabel)
listener.delegate = delegate
listener.resume()

log.info("insomniad v\(InsomniaConstants.helperVersion) gestartet")
dispatchMain()
