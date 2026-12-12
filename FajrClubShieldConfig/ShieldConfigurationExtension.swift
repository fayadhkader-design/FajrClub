import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Renders FajrClub's tranquil warm-obsidian shield over paused apps during
/// Pre-Fajr Bedtime and Salah Focus Windows.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    private let canvas = UIColor(red: 0.043, green: 0.043, blue: 0.051, alpha: 1.0)
    private let copper = UIColor(red: 0.875, green: 0.627, blue: 0.369, alpha: 1.0)
    private let ink = UIColor(red: 0.961, green: 0.949, blue: 0.922, alpha: 1.0)
    private let mutedInk = UIColor(red: 0.647, green: 0.631, blue: 0.604, alpha: 1.0)

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeShieldConfiguration(targetName: application.localizedDisplayName)
    }

    override func configuration(
        shielding application: Application,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeShieldConfiguration(targetName: application.localizedDisplayName ?? category.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeShieldConfiguration(targetName: webDomain.domain)
    }

    override func configuration(
        shielding webDomain: WebDomain,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeShieldConfiguration(targetName: webDomain.domain ?? category.localizedDisplayName)
    }

    private func makeShieldConfiguration(targetName: String?) -> ShieldConfiguration {
        let reason = FocusShieldStateStore.activeReason ?? .manualFocus
        let config = FocusShieldStateStore.loadConfig()
        let iconConfig = UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)
        let icon = UIImage(systemName: "moon", withConfiguration: iconConfig)?
            .withTintColor(copper, renderingMode: .alwaysOriginal)

        let actionCue = config.dhikrUnlockEnabled && !config.strictPartnerUnlockEnabled
            ? "Pray or recite 3 dhikr in FajrClub to unlock."
            : "Tap Unlock in FajrClub, then tap the banner to open."

        let subtitleText: String
        if let targetName, !targetName.isEmpty {
            subtitleText = "\(targetName) is paused. \(reason.shieldSubtitle) \(actionCue)"
        } else {
            subtitleText = "\(reason.shieldSubtitle) \(actionCue)"
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: canvas,
            icon: icon,
            title: ShieldConfiguration.Label(text: reason.shieldTitle, color: ink),
            subtitle: ShieldConfiguration.Label(text: subtitleText, color: mutedInk),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Stay Focused", color: canvas),
            primaryButtonBackgroundColor: copper,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "Unlock in FajrClub", color: copper)
        )
    }
}
