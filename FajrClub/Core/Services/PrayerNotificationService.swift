import Foundation
import Observation
import UserNotifications

/// Manages local prayer reminders, pre-Adhan lead alerts, Fajr-before-Sunrise Last Call,
/// Bedtime wind-down nudges, Friday Jumu'ah, Sunnah fast reminders, and the Focus Shield
/// return notification posted by `FajrClubShieldAction`.
@MainActor
@Observable
public final class PrayerNotificationService: NSObject {
    public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    public private(set) var scheduledCount: Int = 0

    public var onDeepLinkTapped: ((URL) -> Void)?

    private let center = UNUserNotificationCenter.current()
    private let managedPrefixes = [
        "fajrclub.reminder.",
        "fajrclub.preadhan.",
        "fajrclub.lastcall.",
        "fajrclub.bedtime.",
        "fajrclub.jumuah.",
        "fajrclub.sunnahfast."
    ]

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

    /// Cancels today's pre-Sunrise Last Call alert immediately once Fajr is logged or Wake Mission completes.
    public func cancelTodaysFajrLastCall(for date: Date = .now) {
        let dayISO = SharedAlarmStateStore.isoDayString(for: date)
        let id = "fajrclub.lastcall.\(dayISO)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    /// Schedules rolling local reminders comfortably within iOS's 64-notification ceiling.
    public func syncPrayerReminders(
        engine: PrayerEngine,
        location: PrayerLocation,
        preferences: UserPreferences,
        fajrCompletedToday: Bool = false,
        now: Date = .now
    ) async {
        await refreshAuthorizationStatus()

        let pending = await center.pendingNotificationRequests()
        let oldIDs = pending.map(\.identifier).filter { id in
            managedPrefixes.contains { id.hasPrefix($0) }
        }
        if !oldIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
        }

        guard isAuthorized else {
            scheduledCount = 0
            return
        }

        let pausedForExcused = preferences.excusedModeEnabled && preferences.pauseAlarmsWhenExcused
        let alertSound: UNNotificationSound? = preferences.silentPrayerBanners ? nil : .default
        let todayISO = SharedAlarmStateStore.isoDayString(for: now)
        var count = 0

        // 1. Prayer Adhan, Pre-Adhan, Last Call before Sunrise & Bedtime Wind-Down (rolling 3 days)
        if !pausedForExcused {
            for dayOffset in 0..<4 {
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

                // Standard Adhan notifications
                for prayer in Prayer.allCases where preferences.prayerReminderNotifications.contains(prayer) {
                    let fireDate = schedule.time(for: prayer)
                    if fireDate > now.addingTimeInterval(30) && count < 56 {
                        if await addNotification(
                            id: "fajrclub.reminder.\(dayISO).\(prayer.rawValue)",
                            title: prayer.displayName,
                            body: "Time for \(prayer.displayName) in \(location.cityName).",
                            fireDate: fireDate,
                            sound: alertSound,
                            deepLink: prayer == .fajr ? AppConstants.DeepLink.alarmTabURL : AppConstants.DeepLink.todayTabURL
                        ) {
                            count += 1
                        }
                    }

                    // Pre-Adhan lead reminder (first 3 days to keep queue lean)
                    if preferences.preAdhanLeadMinutes > 0 && dayOffset < 3 && count < 56 {
                        let leadDate = fireDate.addingTimeInterval(-Double(preferences.preAdhanLeadMinutes) * 60)
                        if leadDate > now.addingTimeInterval(30) {
                            if await addNotification(
                                id: "fajrclub.preadhan.\(dayISO).\(prayer.rawValue)",
                                title: "\(prayer.displayName) in \(preferences.preAdhanLeadMinutes) min",
                                body: "\(prayer.displayName) starts at \(FajrDateFormatting.timeString(fireDate)).",
                                fireDate: leadDate,
                                sound: alertSound,
                                deepLink: prayer == .fajr ? AppConstants.DeepLink.alarmTabURL : AppConstants.DeepLink.todayTabURL
                            ) {
                                count += 1
                            }
                        }
                    }
                }

                // Fajr Last-Call safety net before Sunrise
                if preferences.preSunriseLastCallMinutes > 0 && count < 58 {
                    let skipToday = (dayISO == todayISO && fajrCompletedToday)
                    let lastCallDate = schedule.sunrise.addingTimeInterval(-Double(preferences.preSunriseLastCallMinutes) * 60)
                    if !skipToday && lastCallDate > now.addingTimeInterval(30) {
                        if await addNotification(
                            id: "fajrclub.lastcall.\(dayISO)",
                            title: "Sunrise in \(preferences.preSunriseLastCallMinutes) min",
                            body: "Last call for Fajr before Sunrise at \(FajrDateFormatting.timeString(schedule.sunrise)).",
                            fireDate: lastCallDate,
                            sound: .default,
                            deepLink: AppConstants.DeepLink.alarmTabURL
                        ) {
                            count += 1
                        }
                    }
                }

                // Dynamic Bedtime Wind-Down reminder (15 min before ideal sleep time for this morning's Fajr)
                if preferences.bedtimeWindDownReminderEnabled && dayOffset > 0 && dayOffset <= 3 && count < 60 {
                    let fajrAlarm = schedule.fajr.addingTimeInterval(Double(preferences.fajrAlarmOffsetMinutes) * 60)
                    let idealBedtime = FajrBedtimeCalculator.bedtime(
                        forFajrAlarm: fajrAlarm,
                        cycles: preferences.sleepCycleGoal
                    )
                    let nudgeDate = idealBedtime.addingTimeInterval(-15 * 60)
                    if nudgeDate > now.addingTimeInterval(30) {
                        if await addNotification(
                            id: "fajrclub.bedtime.\(dayISO)",
                            title: "Wind down for Fajr",
                            body: "Sleep around \(FajrDateFormatting.timeString(idealBedtime)) for tomorrow's \(FajrDateFormatting.timeString(fajrAlarm)) Fajr.",
                            fireDate: nudgeDate,
                            sound: alertSound,
                            deepLink: AppConstants.DeepLink.alarmTabURL
                        ) {
                            count += 1
                        }
                    }
                }
            }
        }

        // 2. Friday Jumu'ah Surah Al-Kahf & Sunnah Fasting Reminders (next 7 days)
        for dayOffset in 0..<7 where count < 63 {
            guard let day = Calendar.current.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let dayISO = SharedAlarmStateStore.isoDayString(for: day)

            if preferences.jumuahReminderEnabled && IslamicCalendarHelper.isFriday(day) {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
                comps.hour = 9
                comps.minute = 0
                if let fireDate = Calendar.current.date(from: comps), fireDate > now.addingTimeInterval(30) {
                    if await addNotification(
                        id: "fajrclub.jumuah.\(dayISO)",
                        title: "Jumu'ah Mubarak",
                        body: "A gentle reminder to read Surah Al-Kahf today.",
                        fireDate: fireDate,
                        sound: alertSound,
                        deepLink: AppConstants.DeepLink.todayTabURL
                    ) {
                        count += 1
                    }
                }
            }

            if preferences.sunnahFastRemindersEnabled,
               let fastReason = IslamicCalendarHelper.tomorrowSunnahFastReason(
                   from: day,
                   dayOffset: preferences.hijriDayOffset
               ) {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
                comps.hour = 20
                comps.minute = 30
                if let fireDate = Calendar.current.date(from: comps), fireDate > now.addingTimeInterval(30) {
                    if await addNotification(
                        id: "fajrclub.sunnahfast.\(dayISO)",
                        title: "Sunnah Fast Tomorrow",
                        body: "Tomorrow is \(fastReason). Make your intention tonight.",
                        fireDate: fireDate,
                        sound: alertSound,
                        deepLink: AppConstants.DeepLink.todayTabURL
                    ) {
                        count += 1
                    }
                }
            }
        }

        scheduledCount = count
    }

    private func addNotification(
        id: String,
        title: String,
        body: String,
        fireDate: Date,
        sound: UNNotificationSound?,
        deepLink: URL
    ) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound
        content.userInfo = ["deepLink": deepLink.absoluteString]

        let comps = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        return (try? await center.add(request)) != nil
    }
}

extension PrayerNotificationService: UNUserNotificationCenterDelegate {
    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        if let rawURL = userInfo["deepLink"] as? String,
           let url = URL(string: rawURL) {
            await MainActor.run {
                self.onDeepLinkTapped?(url)
            }
        }
    }
}
