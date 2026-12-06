import Foundation
import ManagedSettings
import UserNotifications

/// Handles button taps on FajrClub's Salah Focus Shield.
/// Because Apple prohibits `openURL` inside ShieldAction extensions, tapping
/// "I'm Ready to Pray" posts an immediate local notification deep-linking to
/// `fajrclub://shield-unlock` for a crisp 2-tap prayer check-in and unshield.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        route(action: action, completionHandler: completionHandler)
    }

    override func handle(
        action: ShieldAction,
        for category: ActivityCategoryToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        route(action: action, completionHandler: completionHandler)
    }

    override func handle(
        action: ShieldAction,
        for webDomain: WebDomainToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        route(action: action, completionHandler: completionHandler)
    }

    private func route(
        action: ShieldAction,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        switch action {
        case .primaryButtonPressed:
            completionHandler(.close)
        case .secondaryButtonPressed:
            let content = UNMutableNotificationContent()
            let reason = FocusShieldStateStore.activeReason ?? .manualFocus
            content.title = "\(reason.shieldTitle) — Open FajrClub"
            content.body = "Tap to log your Salah check-in or unlock your Focus Shield."
            content.sound = .default
            content.userInfo = [
                "deepLink": AppConstants.DeepLink.shieldUnlockURL.absoluteString
            ]

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
            let request = UNNotificationRequest(
                identifier: FocusShieldStateStore.unlockNotificationIdentifier,
                content: content,
                trigger: trigger
            )

            nonisolated(unsafe) let finish = completionHandler
            UNUserNotificationCenter.current().add(request) { _ in
                finish(.close)
            }
        @unknown default:
            completionHandler(.close)
        }
    }
}
