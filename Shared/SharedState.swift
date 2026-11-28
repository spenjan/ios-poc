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
    /// A reason typed or dictated into the notification that couldn't be judged in
    /// the background; the voice screen starts from it.
    var transcript: String? = nil
}

/// The most recent AI verdict for an app, shown on its shield.
struct VerdictRecord: Codable {
    var token: ApplicationToken
    var allowed: Bool
    var reason: String
    var at: Date
}

enum SharedState {
    private enum Key {
        static let selection = "selection"
        static let enabled = "enabled"
        static let grants = "grants"
        static let pending = "pendingRequest"
        static let names = "appNames"
        static let verdict = "lastVerdict"
        static let prompted = "lastPromptedAt"
    }

    static var lastVerdict: VerdictRecord? {
        get { read(Key.verdict) }
        set { write(newValue, Key.verdict) }
    }

    /// Debounce for the shield's automatic notification: iOS can ask for the
    /// shield configuration several times per display.
    static func shouldPrompt(for token: ApplicationToken, now: Date = .now, every seconds: TimeInterval = 20) -> Bool {
        guard let key = tokenString(token) else { return false }
        var stamps = (Gate.defaults.dictionary(forKey: Key.prompted) as? [String: Double]) ?? [:]
        if let last = stamps[key], now.timeIntervalSince1970 - last < seconds { return false }
        stamps[key] = now.timeIntervalSince1970
        Gate.defaults.set(stamps, forKey: Key.prompted)
        return true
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

    private static func key(for token: ApplicationToken) -> String? { tokenString(token) }

    static func tokenString(_ token: ApplicationToken) -> String? {
        (try? JSONEncoder().encode(token))?.base64EncodedString()
    }

    static func token(from string: String) -> ApplicationToken? {
        guard let data = Data(base64Encoded: string) else { return nil }
        return try? JSONDecoder().decode(ApplicationToken.self, from: data)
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
