import Foundation

public enum InsomniaConstants {
    /// launchd-Label und Mach-Service-Name des Root-Helfers.
    public static let helperLabel = "app.insomnia.helper"
    /// Wird erhöht, wenn sich das Protokoll oder das Verhalten des Helfers ändert.
    public static let helperVersion = 1
    public static let appBundleID = "app.insomnia.Insomnia"
}

/// XPC-Schnittstelle zwischen Insomnia.app (Benutzer) und insomniad (root).
///
/// Ein "Hold" gilt nur, solange die XPC-Verbindung besteht. Stürzt die App ab
/// oder wird sie beendet, verfällt der Hold und der Helfer erlaubt den
/// Ruhezustand sofort wieder.
@objc public protocol InsomniaHelperProtocol {
    /// hold = true: Ruhezustand auch bei zugeklapptem Deckel verhindern.
    /// minimumBattery: unter diesem Akkustand (Prozent) wird der Ruhezustand trotzdem erlaubt.
    func setClamshellHold(_ hold: Bool, minimumBattery: Int, withReply reply: @escaping (Bool, String) -> Void)

    /// Antwort: Helfer-Version, ob `disablesleep` gerade aktiv ist, Grund einer Pause ("" = keine).
    func getStatus(withReply reply: @escaping (Int, Bool, String) -> Void)
}
