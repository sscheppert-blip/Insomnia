import Foundation
import InsomniaShared

enum HelperState: Equatable {
    case unknown
    case notInstalled
    case outdated(Int)
    case idle
    case active
    case paused(String)

    var isInstalled: Bool {
        switch self {
        case .unknown, .notInstalled: return false
        default: return true
        }
    }
}

/// Verbindung zum Root-Helfer. Der Hold lebt so lange wie die XPC-Verbindung.
final class HelperClient {
    var onChange: ((HelperState) -> Void)?

    private(set) var state: HelperState = .unknown {
        didSet { if oldValue != state { onChange?(state) } }
    }

    private var connection: NSXPCConnection?
    private var desiredHold = false
    private var minimumBattery = 10

    func setHold(_ hold: Bool, minimumBattery: Int) {
        guard hold != desiredHold || minimumBattery != self.minimumBattery || !state.isInstalled else { return }
        desiredHold = hold
        self.minimumBattery = minimumBattery
        sync()
    }

    /// Sendet den gewünschten Zustand (erneut) an den Helfer.
    func sync() {
        proxy()?.setClamshellHold(desiredHold, minimumBattery: minimumBattery) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    func refresh() {
        proxy()?.getStatus { [weak self] version, disabled, reason in
            DispatchQueue.main.async {
                guard let self else { return }
                if version < InsomniaConstants.helperVersion {
                    self.state = .outdated(version)
                } else if self.desiredHold && !reason.isEmpty {
                    self.state = .paused(reason)
                } else if disabled {
                    self.state = .active
                } else {
                    self.state = .idle
                }
            }
        }
    }

    /// Nach (De-)Installation: Verbindung neu aufbauen.
    func reconnect() {
        connection?.invalidate()
        connection = nil
        state = .unknown
        sync()
    }

    private func proxy() -> InsomniaHelperProtocol? {
        if connection == nil {
            let c = NSXPCConnection(machServiceName: InsomniaConstants.helperLabel, options: .privileged)
            c.remoteObjectInterface = NSXPCInterface(with: InsomniaHelperProtocol.self)
            c.invalidationHandler = { [weak self, weak c] in
                DispatchQueue.main.async {
                    guard let self, self.connection === c else { return }
                    self.connection = nil
                    self.state = .notInstalled
                }
            }
            c.interruptionHandler = { [weak self] in
                // Helfer wurde neu gestartet -> Hold erneut senden.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.sync() }
            }
            c.resume()
            connection = c
        }
        return connection?.remoteObjectProxyWithErrorHandler { [weak self] error in
            let code = (error as NSError).code
            DispatchQueue.main.async {
                if code == NSXPCConnectionInvalid { self?.state = .notInstalled }
            }
        } as? InsomniaHelperProtocol
    }
}
