import SwiftUI
import UserNotifications

@main
struct GatekeeperApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.refresh() }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        PleadNotifications.registerCategory()
        return true
    }

    // A reply typed or dictated into the plead notification arrives here with the
    // app in the background: judge it without opening Gatekeeper.
    // Tapping the notification itself opens the app; the pending request is already
    // in the App Group, so refreshing brings up the voice screen.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        if response.actionIdentifier == PleadNotifications.replyAction,
           let reply = response as? UNTextInputNotificationResponse {
            let tokenString = response.notification.request.content.userInfo[PleadNotifications.tokenKey] as? String
            await BackgroundJudge.handle(reply: reply.userText, tokenString: tokenString)
            return
        }
        await MainActor.run { AppModel.shared.refresh() }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        await MainActor.run { AppModel.shared.refresh() }
        return [.banner, .sound]
    }
}
