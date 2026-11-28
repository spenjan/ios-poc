import Foundation
import ManagedSettings
import UserNotifications

/// Handles the shield's buttons. A shield action cannot open an app or show UI, so
/// "Ask again" re-posts the reply-able plead notification (the shield configuration
/// already posts one when the shield first appears).
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        switch action {
        case .primaryButtonPressed:
            SharedState.pendingRequest = AccessRequest(token: application, createdAt: .now)
            PleadNotifications.registerCategory()
            PleadNotifications.postPrompt(for: application, appName: SharedState.appName(for: application)) {
                // .defer keeps the shield up and redraws it.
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
