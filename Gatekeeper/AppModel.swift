import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import Observation
import UserNotifications

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    var selection = SharedState.selection
    var enabled = SharedState.isEnabled
    var grants = SharedState.grants
    var pending: AccessRequest?
    var setupError: String?

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .timeSensitive])
            setupError = nil
        } catch {
            setupError = "Screen Time access was not granted: \(error.localizedDescription)"
        }
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    func saveSelection(_ new: FamilyActivitySelection) {
        selection = new
        SharedState.selection = new
        if !new.applicationTokens.isEmpty || !new.categoryTokens.isEmpty, !enabled {
            setEnabled(true)
        } else {
            refresh()
        }
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        SharedState.isEnabled = on
        refresh()
    }

    /// Re-reads shared state, prunes expired unlocks and re-applies the shield.
    func refresh() {
        ShieldManager.apply()
        grants = SharedState.grants
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        if let request = SharedState.pendingRequest, Date.now.timeIntervalSince(request.createdAt) < 600 {
            pending = request
        }
    }

    func plead(for token: ApplicationToken) {
        let request = AccessRequest(token: token, createdAt: .now)
        SharedState.pendingRequest = request
        pending = request
    }

    func finishPleading() {
        SharedState.pendingRequest = nil
        pending = nil
    }

    func appName(for token: ApplicationToken) -> String? {
        SharedState.appName(for: token)
    }

    /// Unlock rules applied in code once the model says yes.
    func grant(_ token: ApplicationToken, decision: Decision) throws {
        precondition(decision.allowed)
        let now = Date.now
        let minutes = min(max(decision.minutes, Judge.minutesRange.lowerBound), Judge.minutesRange.upperBound)
        let grant = UnlockGrant(id: UUID(), token: token, appName: appName(for: token),
                                reason: decision.reason, granted: now,
                                expires: now.addingTimeInterval(TimeInterval(minutes * 60)))

        // Schedule the relock first, so we never unlock something we can't relock.
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let calendar = Calendar.current
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(parts, from: now),
            intervalEnd: calendar.dateComponents(parts, from: grant.expires),
            repeats: false
        )
        try DeviceActivityCenter().startMonitoring(DeviceActivityName("unlock.\(grant.id.uuidString)"), during: schedule)

        // One live unlock per app.
        SharedState.grants = SharedState.grants.filter { $0.token != token } + [grant]
        refresh()
    }

    func relock(_ grant: UnlockGrant) {
        DeviceActivityCenter().stopMonitoring([DeviceActivityName("unlock.\(grant.id.uuidString)")])
        ShieldManager.apply(ending: grant.id)
        grants = SharedState.grants
    }
}
