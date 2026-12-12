import Foundation
import SwiftData

/// Local SwiftData model tracking daily 5-prayer completion, fasting, Excused Mode,
/// Friday Surah Al-Kahf, and Wake Mission completion. Stored strictly on-device.
@Model
public final class DailyPrayerLog {
    @Attribute(.unique) public var dateISO: String
    public var date: Date
    public var fajrCompleted: Bool
    public var dhuhrCompleted: Bool
    public var asrCompleted: Bool
    public var maghribCompleted: Bool
    public var ishaCompleted: Bool
    public var fastedToday: Bool
    public var wakeMissionCompleted: Bool
    public var isExcused: Bool = false
    public var surahKahfCompleted: Bool = false
    public var updatedAt: Date

    public init(
        dateISO: String,
        date: Date = .now,
        fajrCompleted: Bool = false,
        dhuhrCompleted: Bool = false,
        asrCompleted: Bool = false,
        maghribCompleted: Bool = false,
        ishaCompleted: Bool = false,
        fastedToday: Bool = false,
        wakeMissionCompleted: Bool = false,
        isExcused: Bool = false,
        surahKahfCompleted: Bool = false
    ) {
        self.dateISO = dateISO
        self.date = date
        self.fajrCompleted = fajrCompleted
        self.dhuhrCompleted = dhuhrCompleted
        self.asrCompleted = asrCompleted
        self.maghribCompleted = maghribCompleted
        self.ishaCompleted = ishaCompleted
        self.fastedToday = fastedToday
        self.wakeMissionCompleted = wakeMissionCompleted
        self.isExcused = isExcused
        self.surahKahfCompleted = surahKahfCompleted
        self.updatedAt = .now
    }

    public func isCompleted(_ prayer: Prayer) -> Bool {
        switch prayer {
        case .fajr: fajrCompleted
        case .dhuhr: dhuhrCompleted
        case .asr: asrCompleted
        case .maghrib: maghribCompleted
        case .isha: ishaCompleted
        }
    }

    public func setCompleted(_ prayer: Prayer, _ completed: Bool) {
        switch prayer {
        case .fajr: fajrCompleted = completed
        case .dhuhr: dhuhrCompleted = completed
        case .asr: asrCompleted = completed
        case .maghrib: maghribCompleted = completed
        case .isha: ishaCompleted = completed
        }
        updatedAt = .now
    }

    public var completedPrayers: [Prayer] {
        Prayer.allCases.filter { isCompleted($0) }
    }

    public var completedCount: Int {
        completedPrayers.count
    }
}

public struct RecentFajrDay: Identifiable, Hashable, Sendable {
    public let id: String
    public let weekdayInitial: String
    public let isCompleted: Bool
    public let isExcused: Bool
    public let isToday: Bool

    public init(
        id: String,
        weekdayInitial: String,
        isCompleted: Bool,
        isExcused: Bool,
        isToday: Bool
    ) {
        self.id = id
        self.weekdayInitial = weekdayInitial
        self.isCompleted = isCompleted
        self.isExcused = isExcused
        self.isToday = isToday
    }
}

/// Computes current & longest Fajr streaks from local SwiftData logs.
/// Supports both Excused Mode (bridges days cleanly without incrementing or breaking)
/// and Pro Weekly Freeze (forgives up to 1 single-day gap within the past 7 days).
public enum StreakCalculator {
    /// Returns the last 7 calendar days ending on `today` (oldest -> today) for Today's streak card.
    public static func recentSevenDays(
        logsByISO: [String: DailyPrayerLog],
        today: Date = .now,
        calendar: Calendar = .current
    ) -> [RecentFajrDay] {
        let weekdaySymbols = ["S", "M", "T", "W", "T", "F", "S"]
        let startOfToday = calendar.startOfDay(for: today)

        return (-6...0).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { return nil }
            let iso = SharedAlarmStateStore.isoDayString(for: day)
            let weekday = calendar.component(.weekday, from: day) // 1 = Sun ... 7 = Sat
            let initial = weekdaySymbols[max(0, min(6, weekday - 1))]
            let log = logsByISO[iso]
            return RecentFajrDay(
                id: iso,
                weekdayInitial: initial,
                isCompleted: log?.fajrCompleted ?? false,
                isExcused: log?.isExcused ?? false,
                isToday: offset == 0
            )
        }
    }

    public static func currentFajrStreak(
        logsByISO: [String: DailyPrayerLog],
        today: Date = .now,
        calendar: Calendar = .current,
        allowWeeklyFreeze: Bool = false
    ) -> Int {
        var streak = 0
        var freezesRemaining = allowWeeklyFreeze ? 1 : 0
        var cursor = calendar.startOfDay(for: today)

        let todayISO = SharedAlarmStateStore.isoDayString(for: cursor)
        if logsByISO[todayISO]?.fajrCompleted == true {
            streak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        } else {
            // If Fajr hasn't been logged yet today (or today is excused), walk from yesterday
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }

        var daysWalked = 0
        var safetyLimit = 0
        while safetyLimit < 1500 {
            safetyLimit += 1
            let iso = SharedAlarmStateStore.isoDayString(for: cursor)
            if logsByISO[iso]?.fajrCompleted == true {
                streak += 1
                daysWalked += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else if logsByISO[iso]?.isExcused == true {
                // Excused day bridges streak gracefully without incrementing or consuming a freeze
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else if freezesRemaining > 0 && daysWalked < 7 {
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                let prevISO = SharedAlarmStateStore.isoDayString(for: prev)
                if logsByISO[prevISO]?.fajrCompleted == true || logsByISO[prevISO]?.isExcused == true {
                    freezesRemaining -= 1
                    daysWalked += 1
                    cursor = prev
                } else {
                    break
                }
            } else {
                break
            }
        }
        return streak
    }

    public static func longestFajrStreak(logs: [DailyPrayerLog]) -> Int {
        let relevant = logs
            .filter { $0.fajrCompleted || $0.isExcused }
            .sorted { $0.dateISO < $1.dateISO }
        guard !relevant.isEmpty else { return 0 }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var best = 0
        var run = 0
        var previousDate: Date?

        for log in relevant {
            guard let currentDate = formatter.date(from: log.dateISO) else { continue }
            if let prev = previousDate {
                let diff = Calendar(identifier: .gregorian).dateComponents([.day], from: prev, to: currentDate).day ?? 0
                if diff == 0 {
                    continue
                } else if diff > 1 {
                    run = 0
                }
            }
            if log.fajrCompleted {
                run += 1
                best = max(best, run)
            }
            previousDate = currentDate
        }
        return best
    }
}

/// Persisted lightweight app settings stored in the App Group UserDefaults.
public struct UserPreferences: Codable, Hashable, Sendable {
    public var hasCompletedOnboarding: Bool
    public var displayName: String
    public var wakeGoalDescription: String
    public var calculationMethod: CalculationMethod
    public var asrMadhhab: AsrMadhhab
    public var highLatitudeRule: HighLatitudeRule
    public var adjustments: PrayerAdjustments
    public var manualLocation: PrayerLocation?
    public var fajrAlarmEnabled: Bool
    public var fajrAlarmOffsetMinutes: Int
    public var suhoorAlarmEnabled: Bool
    public var suhoorOffsetMinutesBeforeFajr: Int
    public var tahajjudAlarmEnabled: Bool
    public var extraPrayerAlarms: Set<Prayer>
    public var prayerReminderNotifications: Set<Prayer>
    public var alarmTone: AlarmTone
    public var wakeMission: WakeMissionType
    public var registeredBarcodeValue: String?
    public var failsafeReRingEnabled: Bool
    public var ramadanModeEnabled: Bool
    public var streakFreezeEnabled: Bool

    // Tier 1 Preferences (backwards-compatible defaults)
    public var excusedModeEnabled: Bool
    public var pauseAlarmsWhenExcused: Bool
    public var pauseShieldWhenExcused: Bool
    public var sleepCycleGoal: Int
    public var bedtimeWindDownReminderEnabled: Bool
    public var hijriDayOffset: Int
    public var sunnahFastRemindersEnabled: Bool
    public var jumuahReminderEnabled: Bool
    public var preAdhanLeadMinutes: Int
    public var silentPrayerBanners: Bool
    public var preSunriseLastCallMinutes: Int

    public init(
        hasCompletedOnboarding: Bool = false,
        displayName: String = "",
        wakeGoalDescription: String = "Pray Fajr consistently before sunrise",
        calculationMethod: CalculationMethod = .isna,
        asrMadhhab: AsrMadhhab = .shafi,
        highLatitudeRule: HighLatitudeRule = .middleOfTheNight,
        adjustments: PrayerAdjustments = .zero,
        manualLocation: PrayerLocation? = nil,
        fajrAlarmEnabled: Bool = true,
        fajrAlarmOffsetMinutes: Int = 0,
        suhoorAlarmEnabled: Bool = false,
        suhoorOffsetMinutesBeforeFajr: Int = 45,
        tahajjudAlarmEnabled: Bool = false,
        extraPrayerAlarms: Set<Prayer> = [],
        prayerReminderNotifications: Set<Prayer> = [.fajr, .dhuhr, .asr, .maghrib, .isha],
        alarmTone: AlarmTone = .dawnHorizon,
        wakeMission: WakeMissionType = .tapAwake,
        registeredBarcodeValue: String? = nil,
        failsafeReRingEnabled: Bool = false,
        ramadanModeEnabled: Bool = true,
        streakFreezeEnabled: Bool = true,
        excusedModeEnabled: Bool = false,
        pauseAlarmsWhenExcused: Bool = true,
        pauseShieldWhenExcused: Bool = true,
        sleepCycleGoal: Int = 5,
        bedtimeWindDownReminderEnabled: Bool = false,
        hijriDayOffset: Int = 0,
        sunnahFastRemindersEnabled: Bool = false,
        jumuahReminderEnabled: Bool = true,
        preAdhanLeadMinutes: Int = 0,
        silentPrayerBanners: Bool = false,
        preSunriseLastCallMinutes: Int = 15
    ) {
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.displayName = displayName
        self.wakeGoalDescription = wakeGoalDescription
        self.calculationMethod = calculationMethod
        self.asrMadhhab = asrMadhhab
        self.highLatitudeRule = highLatitudeRule
        self.adjustments = adjustments
        self.manualLocation = manualLocation
        self.fajrAlarmEnabled = fajrAlarmEnabled
        self.fajrAlarmOffsetMinutes = fajrAlarmOffsetMinutes
        self.suhoorAlarmEnabled = suhoorAlarmEnabled
        self.suhoorOffsetMinutesBeforeFajr = suhoorOffsetMinutesBeforeFajr
        self.tahajjudAlarmEnabled = tahajjudAlarmEnabled
        self.extraPrayerAlarms = extraPrayerAlarms
        self.prayerReminderNotifications = prayerReminderNotifications
        self.alarmTone = alarmTone
        self.wakeMission = wakeMission
        self.registeredBarcodeValue = registeredBarcodeValue
        self.failsafeReRingEnabled = failsafeReRingEnabled
        self.ramadanModeEnabled = ramadanModeEnabled
        self.streakFreezeEnabled = streakFreezeEnabled
        self.excusedModeEnabled = excusedModeEnabled
        self.pauseAlarmsWhenExcused = pauseAlarmsWhenExcused
        self.pauseShieldWhenExcused = pauseShieldWhenExcused
        self.sleepCycleGoal = sleepCycleGoal
        self.bedtimeWindDownReminderEnabled = bedtimeWindDownReminderEnabled
        self.hijriDayOffset = hijriDayOffset
        self.sunnahFastRemindersEnabled = sunnahFastRemindersEnabled
        self.jumuahReminderEnabled = jumuahReminderEnabled
        self.preAdhanLeadMinutes = preAdhanLeadMinutes
        self.silentPrayerBanners = silentPrayerBanners
        self.preSunriseLastCallMinutes = preSunriseLastCallMinutes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        wakeGoalDescription = try c.decodeIfPresent(String.self, forKey: .wakeGoalDescription) ?? "Pray Fajr consistently before sunrise"
        calculationMethod = try c.decodeIfPresent(CalculationMethod.self, forKey: .calculationMethod) ?? .isna
        asrMadhhab = try c.decodeIfPresent(AsrMadhhab.self, forKey: .asrMadhhab) ?? .shafi
        highLatitudeRule = try c.decodeIfPresent(HighLatitudeRule.self, forKey: .highLatitudeRule) ?? .middleOfTheNight
        adjustments = try c.decodeIfPresent(PrayerAdjustments.self, forKey: .adjustments) ?? .zero
        manualLocation = try c.decodeIfPresent(PrayerLocation.self, forKey: .manualLocation)
        fajrAlarmEnabled = try c.decodeIfPresent(Bool.self, forKey: .fajrAlarmEnabled) ?? true
        fajrAlarmOffsetMinutes = try c.decodeIfPresent(Int.self, forKey: .fajrAlarmOffsetMinutes) ?? 0
        suhoorAlarmEnabled = try c.decodeIfPresent(Bool.self, forKey: .suhoorAlarmEnabled) ?? false
        suhoorOffsetMinutesBeforeFajr = try c.decodeIfPresent(Int.self, forKey: .suhoorOffsetMinutesBeforeFajr) ?? 45
        tahajjudAlarmEnabled = try c.decodeIfPresent(Bool.self, forKey: .tahajjudAlarmEnabled) ?? false
        extraPrayerAlarms = try c.decodeIfPresent(Set<Prayer>.self, forKey: .extraPrayerAlarms) ?? []
        prayerReminderNotifications = try c.decodeIfPresent(Set<Prayer>.self, forKey: .prayerReminderNotifications)
            ?? [.fajr, .dhuhr, .asr, .maghrib, .isha]
        alarmTone = try c.decodeIfPresent(AlarmTone.self, forKey: .alarmTone) ?? .dawnHorizon
        wakeMission = try c.decodeIfPresent(WakeMissionType.self, forKey: .wakeMission) ?? .tapAwake
        registeredBarcodeValue = try c.decodeIfPresent(String.self, forKey: .registeredBarcodeValue)
        failsafeReRingEnabled = try c.decodeIfPresent(Bool.self, forKey: .failsafeReRingEnabled) ?? false
        ramadanModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .ramadanModeEnabled) ?? true
        streakFreezeEnabled = try c.decodeIfPresent(Bool.self, forKey: .streakFreezeEnabled) ?? true
        excusedModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .excusedModeEnabled) ?? false
        pauseAlarmsWhenExcused = try c.decodeIfPresent(Bool.self, forKey: .pauseAlarmsWhenExcused) ?? true
        pauseShieldWhenExcused = try c.decodeIfPresent(Bool.self, forKey: .pauseShieldWhenExcused) ?? true
        sleepCycleGoal = try c.decodeIfPresent(Int.self, forKey: .sleepCycleGoal) ?? 5
        bedtimeWindDownReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .bedtimeWindDownReminderEnabled) ?? false
        hijriDayOffset = try c.decodeIfPresent(Int.self, forKey: .hijriDayOffset) ?? 0
        sunnahFastRemindersEnabled = try c.decodeIfPresent(Bool.self, forKey: .sunnahFastRemindersEnabled) ?? false
        jumuahReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .jumuahReminderEnabled) ?? true
        preAdhanLeadMinutes = try c.decodeIfPresent(Int.self, forKey: .preAdhanLeadMinutes) ?? 0
        silentPrayerBanners = try c.decodeIfPresent(Bool.self, forKey: .silentPrayerBanners) ?? false
        preSunriseLastCallMinutes = try c.decodeIfPresent(Int.self, forKey: .preSunriseLastCallMinutes) ?? 15
    }

    /// Tailors alarm tone, offset, Last Call, bedtime reminders, and regional calculation
    /// automatically from the user's onboarding answers.
    public mutating func applyOnboardingProfile(
        sleeper: FajrSleeperProfile,
        obstacle: FajrMainObstacle,
        location: PrayerLocation,
        didManuallyChooseMethod: Bool = false,
        isPro: Bool = false
    ) {
        if !didManuallyChooseMethod {
            calculationMethod = CalculationMethod.recommended(
                forLatitude: location.latitude,
                longitude: location.longitude
            )
        }

        fajrAlarmEnabled = true

        switch sleeper {
        case .light:
            alarmTone = .dawnHorizon
            fajrAlarmOffsetMinutes = 0
            preSunriseLastCallMinutes = 15
            wakeMission = .tapAwake
        case .snoozer:
            alarmTone = .dawnHorizon
            fajrAlarmOffsetMinutes = 0
            preSunriseLastCallMinutes = 20
            wakeMission = isPro ? .morningDhikr : .tapAwake
            failsafeReRingEnabled = isPro
        case .deep:
            alarmTone = .fajrBell
            fajrAlarmOffsetMinutes = -10
            preSunriseLastCallMinutes = 20
            wakeMission = isPro ? .wuduCheckIn : .tapAwake
            failsafeReRingEnabled = isPro
        }

        switch obstacle {
        case .lateScrolling:
            wakeGoalDescription = "Wind down early and wake up for Fajr"
            sleepCycleGoal = 5
            bedtimeWindDownReminderEnabled = true
        case .silentMode:
            wakeGoalDescription = "Wake up reliably even in Silent Mode"
            bedtimeWindDownReminderEnabled = false
        case .wakingAlone:
            wakeGoalDescription = "Pray Fajr with friends or an MSA"
            bedtimeWindDownReminderEnabled = false
        }
    }
}

public enum UserPreferencesStore {
    private static let key = "fajrclub.userPreferences.v1"

    public static func load() -> UserPreferences {
        guard let data = AppConstants.sharedDefaults.data(forKey: key),
              let prefs = try? JSONDecoder().decode(UserPreferences.self, from: data) else {
            return UserPreferences()
        }
        return prefs
    }

    public static func save(_ prefs: UserPreferences) {
        if let data = try? JSONEncoder().encode(prefs) {
            AppConstants.sharedDefaults.set(data, forKey: key)
        }
        SharedAlarmStateStore.isFailsafeEnabled = prefs.failsafeReRingEnabled
        SharedAlarmStateStore.selectedAlarmTone = prefs.alarmTone
    }
}
