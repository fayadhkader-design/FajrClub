import Foundation
import Observation
import UserNotifications

/// Manages local Adhan reminder notifications and intercepts the 2-tap Focus Shield
/// unlock notification posted by `FajrClubShieldAction`.
@MainActor
@Observable
public final class PrayerNotificationService: NSObject {
    public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    public private(set) var scheduledCount: Int = 0

    public var onDeepLinkTapped: ((URL) -> Void)?

    private let center = UNUserNotificationCenter.current()
    private let prayerPrefix = "fajrclub.reminder."

    public override init() {
        super.init()
        center.delegate = self
        Task { await refreshAuthorizationStatus() }
    }

    public var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    public func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    @discardableResult
    public func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshAuthorizationStatus()
        return granted
    }

    /// Schedules rolling 5-day local notifications for each prayer enabled in `enabledPrayers`.
    public func syncPrayerReminders(
        engine: PrayerEngine,
        location: PrayerLocation,
        preferences: UserPreferences,
        now: Date = .now
    ) async {
        await refreshAuthorizationStatus()

        let pending = await center.pendingNotificationRequests()
        let oldIDs = pending.map(\.identifier).filter { $0.hasPrefix(prayerPrefix) }
        if !oldIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
        }

        guard isAuthorized, !preferences.prayerReminderNotifications.isEmpty else {
            scheduledCount = 0
            return
        }

        var count = 0
        for dayOffset in 0..<5 {
            guard let day = Calendar.current.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let schedule = engine.schedule(
                for: day,
                location: location,
                method: preferences.calculationMethod,
                madhhab: preferences.asrMadhhab,
                highLatitudeRule: preferences.highLatitudeRule,
                adjustments: preferences.adjustments
            )
            let dayISO = SharedAlarmStateStore.isoDayString(for: day)

            for prayer in Prayer.allCases where preferences.prayerReminderNotifications.contains(prayer) {
                let fireDate = schedule.time(for: prayer)
                guard fireDate > now.addingTimeInterval(30) else { continue }

                let content = UNMutableNotificationContent()
                content.title = "Time for \(prayer.displayName) (\(prayer.arabicName))"
                content.body = "\(prayer.tagline) • \(location.cityName). Tap to log your prayer."
                content.sound = .default
                content.userInfo = [
                    "deepLink": AppConstants.DeepLink.alarmTabURL.absoluteString
                ]

                let comps = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute, .second],
                    from: fireDate
                )
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "\(prayerPrefix)\(dayISO).\(prayer.rawValue)",
                    content: content,
                    trigger: trigger
                )
                if (try? await center.add(request)) != nil {
                    count += 1
                }
            }
        }
        scheduledCount = count
    }
}

extension PrayerNotificationService: UNUserNotificationCenterDelegate {
    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let rawDeepLink = response.notification.request.content.userInfo["deepLink"] as? String
        if let rawDeepLink, let url = URL(string: rawDeepLink) {
            await MainActor.run { [weak self] in
                self?.onDeepLinkTapped?(url)
            }
        }
    }
}
