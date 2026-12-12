import Foundation
import Observation
@preconcurrency import UserNotifications

/// Thread-safe singleton Objective-C delegate for `UNUserNotificationCenter`.
///
/// Uses the classic completion-handler delegate methods instead of Swift 6's `nonisolated async`
/// overloads so UIKit's completion callbacks are guaranteed to execute on the main thread
/// (avoiding `_dispatch_assert_queue_fail` crashes when tapping any notification banner).
/// Also buffers deep-link URLs delivered during cold launch before SwiftUI attaches a handler.
public final class NotificationCenterDelegateBridge: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    public static let shared = NotificationCenterDelegateBridge()

    private let lock = NSLock()
    private var pendingDeepLinkURL: URL?
    private var deepLinkHandler: (@MainActor @Sendable (URL) -> Void)?

    private override init() {
        super.init()
    }

    /// Installs this bridge as `UNUserNotificationCenter.current().delegate`.
    /// Call synchronously in `UIApplicationDelegate.application(_:didFinishLaunchingWithOptions:)`.
    public func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    @MainActor
    public func setDeepLinkHandler(_ handler: (@MainActor @Sendable (URL) -> Void)?) {
        let buffered: URL?
        lock.lock()
        deepLinkHandler = handler
        buffered = handler != nil ? pendingDeepLinkURL : nil
        if buffered != nil {
            pendingDeepLinkURL = nil
        }
        lock.unlock()

        if let buffered, let handler {
            Task { @MainActor in
                handler(buffered)
            }
        }
    }

    /// Delivers or buffers a deep-link URL safely onto the main actor.
    public func handleIncomingDeepLink(_ url: URL) {
        let handler: (@MainActor @Sendable (URL) -> Void)?
        lock.lock()
        handler = deepLinkHandler
        if handler == nil {
            pendingDeepLinkURL = url
        }
        lock.unlock()

        guard let handler else { return }
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                handler(url)
            }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    handler(url)
                }
            }
        }
    }

    /// Test helper to reset buffered state cleanly between unit test cases.
    public func resetForTesting() {
        lock.lock()
        pendingDeepLinkURL = nil
        deepLinkHandler = nil
        lock.unlock()
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        nonisolated(unsafe) let finish = completionHandler
        if Thread.isMainThread {
            finish([.banner, .list, .sound])
        } else {
            DispatchQueue.main.async {
                finish([.banner, .list, .sound])
            }
        }
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let rawURL = response.notification.request.content.userInfo["deepLink"] as? String
        let parsedURL = rawURL.flatMap(URL.init(string:))
        nonisolated(unsafe) let finish = completionHandler

        let deliverAndComplete: @Sendable () -> Void = {
            if let parsedURL {
                self.handleIncomingDeepLink(parsedURL)
            }
            finish()
        }

        if Thread.isMainThread {
            deliverAndComplete()
        } else {
            DispatchQueue.main.async(execute: deliverAndComplete)
        }
    }
}

/// Manages local prayer reminders, pre-Adhan lead alerts, Fajr-before-Sunrise Last Call,
/// Bedtime wind-down nudges, Friday Jumu'ah, Sunnah fast reminders, and the Focus Shield
/// return notification posted by `FajrClubShieldAction`.
@MainActor
@Observable
public final class PrayerNotificationService: NSObject {
    public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    public private(set) var scheduledCount: Int = 0

    public var onDeepLinkTapped: (@MainActor @Sendable (URL) -> Void)? {
        didSet {
            guard registersAsDelegate else { return }
            NotificationCenterDelegateBridge.shared.setDeepLinkHandler(onDeepLinkTapped)
        }
    }

    private let center = UNUserNotificationCenter.current()
    private let registersAsDelegate: Bool
    private let managedPrefixes = [
        "fajrclub.reminder.",
        "fajrclub.preadhan.",
        "fajrclub.lastcall.",
        "fajrclub.bedtime.",
        "fajrclub.jumuah.",
        "fajrclub.sunnahfast."
    ]

    public init(registerAsDelegate: Bool = true) {
        self.registersAsDelegate = registerAsDelegate
        super.init()
        if registerAsDelegate {
            NotificationCenterDelegateBridge.shared.install()
        }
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

    public static let trialDayFiveReminderID = "fajrclub.trial.day5reminder"

    /// Computes the local fire date 5 days after a 7-day free trial starts.
    public nonisolated static func trialDayFiveReminderDate(from startDate: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 5, to: startDate) ?? startDate.addingTimeInterval(5 * 86_400)
    }

    /// Schedules a real local Day-5 reminder notification when a 7-day Pro free trial begins.
    public func scheduleTrialDayFiveReminder(
        from startDate: Date = .now,
        renewalPrice: String,
        billingPeriod: String
    ) async {
        await refreshAuthorizationStatus()
        if !isAuthorized {
            _ = await requestAuthorization()
        }
        guard isAuthorized else { return }

        center.removePendingNotificationRequests(withIdentifiers: [Self.trialDayFiveReminderID])
        let fireDate = Self.trialDayFiveReminderDate(from: startDate)
        _ = await addNotification(
            id: Self.trialDayFiveReminderID,
            title: "Your FajrClub Pro trial ends in 2 days",
            body: "Your plan renews at \(renewalPrice) \(billingPeriod) on Day 7. Manage or cancel anytime in Settings.",
            fireDate: fireDate,
            sound: .default,
            deepLink: AppConstants.DeepLink.todayTabURL
        )
    }

    public func cancelTrialDayFiveReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.trialDayFiveReminderID])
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
