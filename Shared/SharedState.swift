import Foundation
import FamilyControls
import ManagedSettings

/// State shared between the app and its extensions through the App Group.
enum Gate {
    static let appGroup = "group.com.spencerjanis.poc.gatekeeper"
    static let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("gatekeeper"))
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
}

/// One AI-approved unlock of one app.
struct UnlockGrant: Codable, Identifiable, Hashable {
    var id: UUID
    var token: ApplicationToken
    var appName: String?
    var reason: String
    var granted: Date
    var expires: Date
}

/// The user tapped "Ask for access" on a shield; the app picks this up when it opens.
struct AccessRequest: Codable, Equatable {
    var token: ApplicationToken
    var createdAt: Date
}

enum SharedState {
    private enum Key {
        static let selection = "selection"
        static let enabled = "enabled"
        static let grants = "grants"
        static let pending = "pendingRequest"
        static let names = "appNames"
    }

    static var selection: FamilyActivitySelection {
        get { read(Key.selection) ?? FamilyActivitySelection() }
        set { write(newValue, Key.selection) }
    }

    static var isEnabled: Bool {
        get { Gate.defaults.bool(forKey: Key.enabled) }
        set { Gate.defaults.set(newValue, forKey: Key.enabled) }
    }

    static var grants: [UnlockGrant] {
        get { read(Key.grants) ?? [] }
        set { write(newValue, Key.grants) }
    }

    static var pendingRequest: AccessRequest? {
        get { read(Key.pending) }
        set {
            if let newValue { write(newValue, Key.pending) } else { Gate.defaults.removeObject(forKey: Key.pending) }
        }
    }

    /// App names are opaque to the main app (tokens only). The shield configuration
    /// extension sees the display name, so it caches it here for the AI prompt.
    /// Best effort: if the system blocks the write, the prompt just says "this app".
    static func appName(for token: ApplicationToken) -> String? {
        guard let key = key(for: token) else { return nil }
        return (Gate.defaults.dictionary(forKey: Key.names) as? [String: String])?[key]
    }

    static func setAppName(_ name: String, for token: ApplicationToken) {
        guard let key = key(for: token) else { return }
        var names = (Gate.defaults.dictionary(forKey: Key.names) as? [String: String]) ?? [:]
        guard names[key] != name else { return }
        names[key] = name
        Gate.defaults.set(names, forKey: Key.names)
    }

    private static func key(for token: ApplicationToken) -> String? {
        (try? JSONEncoder().encode(token))?.base64EncodedString()
    }

    private static func read<T: Decodable>(_ key: String) -> T? {
        guard let data = Gate.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { Gate.defaults.set(data, forKey: key) }
    }
}

enum ShieldManager {
    /// Recomputes the shield from the selection minus apps with a live unlock.
    /// Pass `ending` to drop a specific grant (used when its monitor interval ends).
    static func apply(now: Date = .now, ending grantID: UUID? = nil) {
        let live = SharedState.grants.filter { $0.expires > now && $0.id != grantID }
        SharedState.grants = live

        guard SharedState.isEnabled else {
            Gate.store.clearAllSettings()
            return
        }

        let unlocked = Set(live.map(\.token))
        let selection = SharedState.selection
        let apps = selection.applicationTokens.subtracting(unlocked)
        Gate.store.shield.applications = apps.isEmpty ? nil : apps
        Gate.store.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens, except: unlocked)
    }
}
