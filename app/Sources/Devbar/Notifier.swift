import AppKit
import UserNotifications
import DevbarCore

/// Notifiche di macOS sugli aggiornamenti, con i pulsanti Changelog e Aggiorna.
@MainActor
final class Notifier: NSObject, UpdateNotifying {
    private static let changelog = "changelog"
    private static let update = "update"
    private let onUpdate: @MainActor () -> Void

    /// nil fuori da un bundle .app: UNUserNotificationCenter lì termina il processo.
    init?(onUpdate: @escaping @MainActor () -> Void) {
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundlePath.hasSuffix(".app") else { return nil }
        self.onUpdate = onUpdate
        super.init()
        let log = UNNotificationAction(identifier: Self.changelog, title: "Changelog")
        let go = UNNotificationAction(identifier: Self.update, title: "Aggiorna")
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "offer", actions: [go, log], intentIdentifiers: []),
            UNNotificationCategory(identifier: "info", actions: [log], intentIdentifiers: []),
        ])
    }

    /// Il permesso si chiede alla prima notifica; se è negato resta la riga nel pannello.
    func post(_ notice: UpdateNotice) {
        let title = notice.title, body = notice.body, url = notice.changelogURL.absoluteString
        let category = notice.offersUpdate ? "offer" : "info"
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = body
            c.sound = .default
            c.categoryIdentifier = category
            c.userInfo = ["url": url]
            // stesso id: la notifica nuova sostituisce la precedente
            try? await center.add(UNNotificationRequest(identifier: "devbar-update", content: c, trigger: nil))
        }
    }

    fileprivate func handle(action: String, url: String?) {
        if action == Self.update { onUpdate(); return }
        if action != UNNotificationDismissActionIdentifier, let url, let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let action = response.actionIdentifier
        let url = response.notification.request.content.userInfo["url"] as? String
        Task { @MainActor in self.handle(action: action, url: url) }
        done()
    }
}
