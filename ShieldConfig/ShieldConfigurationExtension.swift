import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Draws the screen iOS shows when a blocked app is opened. Shields can only show
/// an icon, text and two buttons, so the voice flow happens in the Gatekeeper app.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(for: application)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(for: application)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        base(title: "Blocked by Gatekeeper", subtitle: "Websites can't be unlocked by voice in this POC.", button: "Close")
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        configuration(shielding: webDomain)
    }

    private func make(for application: Application) -> ShieldConfiguration {
        let name = application.localizedDisplayName ?? "This app"
        var waiting = false
        if let token = application.token {
            if let display = application.localizedDisplayName {
                SharedState.setAppName(display, for: token)
            }
            if let pending = SharedState.pendingRequest, pending.token == token,
               Date.now.timeIntervalSince(pending.createdAt) < 300 {
                waiting = true
            }
        }
        if waiting {
            return base(
                title: "Tap the notification",
                subtitle: "Gatekeeper is waiting to hear why you need \(name).",
                button: "Send it again"
            )
        }
        return base(
            title: "\(name) is gated",
            subtitle: "Make your case out loud. An on-device AI decides if it's good enough.",
            button: "Ask for access"
        )
    }

    private func base(title: String, subtitle: String, button: String) -> ShieldConfiguration {
        let icon = UIImage(systemName: "mic.circle.fill")?
            .withTintColor(.systemOrange, renderingMode: .alwaysOriginal)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor.black.withAlphaComponent(0.6),
            icon: icon,
            title: .init(text: title, color: .white),
            subtitle: .init(text: subtitle, color: .lightGray),
            primaryButtonLabel: .init(text: button, color: .black),
            primaryButtonBackgroundColor: .systemOrange,
            secondaryButtonLabel: .init(text: "Never mind", color: .lightGray)
        )
    }
}
