import DeviceActivity
import Foundation

/// Each unlock schedules a one-off DeviceActivity interval named "unlock.<grant id>".
/// When it ends, iOS wakes this extension, which puts the shield back.
final class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        let raw = activity.rawValue
        guard raw.hasPrefix("unlock.") else { return }
        let id = UUID(uuidString: String(raw.dropFirst("unlock.".count)))
        ShieldManager.apply(ending: id)
        DeviceActivityCenter().stopMonitoring([activity])
    }
}
