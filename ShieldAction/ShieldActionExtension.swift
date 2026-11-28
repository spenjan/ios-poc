import Foundation
import ManagedSettings
import UserNotifications

/// Handles the shield's buttons. A shield action cannot open an app or show UI, so
/// "Ask for access" saves the request to the App Group and posts a local
/// notification; tapping it opens Gatekeeper straight into the voice screen.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        switch action {
        case .primaryButtonPressed:
            SharedState.pendingRequest = AccessRequest(token: application, createdAt: .now)
            let name = SharedState.appName(for: application) ?? "this app"
            notify(title: "Make your case",
                   body: "Tap to tell Gatekeeper why you need \(name) right now.",
                   plead: true) {
                // .defer keeps the shield up and redraws it ("Tap the notification").
                completionHandler(.defer)
            }
        case .secondaryButtonPressed:
            completionHandler(.close)
        @unknown default:
            completionHandler(.close)
        }
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(.close)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        guard action == .primaryButtonPressed else { return completionHandler(.close) }
        notify(title: "Pick the app itself",
               body: "This app is blocked through a whole category. Select it individually in Gatekeeper to unlock it by voice.",
               plead: false) {
            completionHandler(.close)
        }
    }

    private func notify(title: String, body: String, plead: Bool, done: @escaping () -> Void) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["plead": plead]
        let request = UNNotificationRequest(identifier: "gatekeeper.plead", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in done() }
    }
}
