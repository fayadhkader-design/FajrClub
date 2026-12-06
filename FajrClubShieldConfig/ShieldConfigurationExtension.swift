import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Renders FajrClub's calm dark-dawn branded shield screen over user-selected
/// distracting apps during Pre-Fajr Bedtime Wind-Down and Salah Focus Windows.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    private let obsidian = UIColor(red: 0.035, green: 0.047, blue: 0.071, alpha: 1.0)
    private let horizonGold = UIColor(red: 0.898, green: 0.663, blue: 0.322, alpha: 1.0)
    private let softWhite = UIColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
    private let mutedText = UIColor(red: 0.72, green: 0.76, blue: 0.84, alpha: 1.0)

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
        let iconConfig = UIImage.SymbolConfiguration(pointSize: 48, weight: .semibold)
        let icon = UIImage(systemName: "moon.stars.fill", withConfiguration: iconConfig)?
            .withTintColor(horizonGold, renderingMode: .alwaysOriginal)

        let subtitleText: String
        if let targetName, !targetName.isEmpty {
            subtitleText = "\(targetName) is paused by FajrClub. \(reason.shieldSubtitle)"
        } else {
            subtitleText = reason.shieldSubtitle
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: obsidian,
            icon: icon,
            title: ShieldConfiguration.Label(text: reason.shieldTitle, color: softWhite),
            subtitle: ShieldConfiguration.Label(text: subtitleText, color: mutedText),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Keep Focused", color: obsidian),
            primaryButtonBackgroundColor: horizonGold,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "I'm Ready to Pray", color: horizonGold)
        )
    }
}
