import Foundation
import UserNotifications

/// Mitteilungen als Ersatz für ein (verstecktes) Menüleisten-Symbol.
///
/// Beim ersten Start fragt macOS um Erlaubnis. Mitteilungen, die vorher
/// entstehen, werden gepuffert und nach der Zustimmung zugestellt –
/// sonst verwirft macOS sie still.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private var resolved = false
    private var authorized = false
    private var pending: [UNNotificationRequest] = []

    func requestAuthorization() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, error in
            if let error { NSLog("Insomnia: Mitteilungen nicht möglich: \(error.localizedDescription)") }
            DispatchQueue.main.async {
                guard let self else { return }
                self.resolved = true
                self.authorized = granted
                let queued = self.pending
                self.pending.removeAll()
                if granted { queued.forEach { center.add($0) } }
            }
        }
    }

    func post(_ title: String, _ body: String, id: String = UUID().uuidString) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)

        if !resolved {
            pending.removeAll { $0.identifier == id }
            pending.append(request)
        } else if authorized {
            UNUserNotificationCenter.current().add(request)
        }
    }

    // Auch anzeigen, wenn das Einstellungsfenster gerade vorne ist.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
