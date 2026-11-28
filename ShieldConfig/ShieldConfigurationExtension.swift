import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Draws the screen iOS shows when a blocked app is opened. Shields can only show
/// an icon, text and two buttons, so as soon as the shield is drawn this posts a
/// notification the user can reply to (by voice, via keyboard dictation) without
/// leaving the shield.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(for: application)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(for: application)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        base(title: "Blocked by Gatekeeper", subtitle: "Websites can't be unlocked by voice in this POC.",
             button: "Close", tint: .systemOrange)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        configuration(shielding: webDomain)
    }

    private func make(for application: Application) -> ShieldConfiguration {
        let name = application.localizedDisplayName ?? "This app"
        guard let token = application.token else {
            return base(title: "\(name) is gated", subtitle: "Open Gatekeeper to make your case.",
                        button: "Close", tint: .systemOrange)
        }
        if let display = application.localizedDisplayName {
            SharedState.setAppName(display, for: token)
        }

        // Prompt right away, no button tap needed. Debounced per app.
        if SharedState.shouldPrompt(for: token) {
            SharedState.pendingRequest = AccessRequest(token: token, createdAt: .now)
            PleadNotifications.registerCategory()
            PleadNotifications.postPrompt(for: token, appName: application.localizedDisplayName)
        }

        if let verdict = SharedState.lastVerdict, verdict.token == token, !verdict.allowed,
           Date.now.timeIntervalSince(verdict.at) < 600 {
            return base(
                title: "Denied",
                subtitle: verdict.reason + "\n\nPull down the notification to try again.",
                button: "Ask again",
                tint: .systemRed
            )
        }
        return base(
            title: "\(name) is gated",
            subtitle: "Pull down the notification and say why you need it. An on-device AI decides.",
            button: "Ask again",
            tint: .systemOrange
        )
    }

    private func base(title: String, subtitle: String, button: String, tint: UIColor) -> ShieldConfiguration {
        let icon = UIImage(systemName: "mic.circle.fill")?
            .withTintColor(tint, renderingMode: .alwaysOriginal)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor.black.withAlphaComponent(0.6),
            icon: icon,
            title: .init(text: title, color: .white),
            subtitle: .init(text: subtitle, color: .lightGray),
            primaryButtonLabel: .init(text: button, color: .black),
            primaryButtonBackgroundColor: tint,
            secondaryButtonLabel: .init(text: "Never mind", color: .lightGray)
        )
    }
}
