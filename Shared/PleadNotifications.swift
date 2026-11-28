import Foundation
import ManagedSettings
import UserNotifications

/// Notifications that let the user plead from on top of the shield: pull the banner
/// down, dictate (keyboard mic) or type a reason, send. iOS wakes Gatekeeper in the
/// background with the text; no app switch.
enum PleadNotifications {
    static let category = "gatekeeper.plead"
    static let replyAction = "gatekeeper.plead.reply"
    static let tokenKey = "token"
    static let identifier = "gatekeeper.plead"

    static func registerCategory() {
        let reply = UNTextInputNotificationAction(
            identifier: replyAction,
            title: "Make your case",
            options: [],
            textInputButtonTitle: "Send",
            textInputPlaceholder: "Why do you need it right now?"
        )
        let category = UNNotificationCategory(
            identifier: category,
            actions: [reply],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// Posts the "why do you need it?" prompt for one app. Replaces any earlier prompt.
    static func postPrompt(for token: ApplicationToken, appName: String?,
                           title: String? = nil, body: String? = nil,
                           completion: (() -> Void)? = nil) {
        let name = appName ?? "this app"
        let content = UNMutableNotificationContent()
        content.title = title ?? "Why do you need \(name)?"
        content.body = body ?? "Pull down, tap the mic on the keyboard, and make your case."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = category
        if let string = SharedState.tokenString(token) {
            content.userInfo = [tokenKey: string]
        }
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in completion?() }
    }

    /// A plain result notification (granted, or an error that needs the app).
    static func postResult(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
