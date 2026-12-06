import Foundation
import SwiftData

/// Local SwiftData model tracking daily 5-prayer completion, Ramadan fasting,
/// and Wake Mission completion. Stored strictly on-device.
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
        wakeMissionCompleted: Bool = false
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

/// Computes current & longest Fajr streaks from local SwiftData logs.
public enum StreakCalculator {
    /// Computes the current Fajr streak. When `allowWeeklyFreeze` is `true` (FajrClub Pro),
    /// up to 1 single-day missed Fajr gap within the past 7 days is automatically forgiven
    /// so an exhausted morning never wipes out a month-long streak.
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
            // If Fajr hasn't been logged yet today, check yesterday to preserve active streak
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }

        var daysWalked = 0
        while true {
            let iso = SharedAlarmStateStore.isoDayString(for: cursor)
            if logsByISO[iso]?.fajrCompleted == true {
                streak += 1
                daysWalked += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else if freezesRemaining > 0 && daysWalked < 7 {
                // Only spend the freeze if the day before this gap actually had Fajr logged
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                let prevISO = SharedAlarmStateStore.isoDayString(for: prev)
                if logsByISO[prevISO]?.fajrCompleted == true {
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
        let completedDates = Set(logs.filter(\.fajrCompleted).map(\.dateISO)).sorted()
        guard !completedDates.isEmpty else { return 0 }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var best = 1
        var run = 1
        var previousDate = formatter.date(from: completedDates[0])

        for iso in completedDates.dropFirst() {
            guard let currentDate = formatter.date(from: iso), let prev = previousDate else {
                previousDate = formatter.date(from: iso)
                run = 1
                continue
            }
            let diff = Calendar(identifier: .gregorian).dateComponents([.day], from: prev, to: currentDate).day ?? 0
            if diff == 1 {
                run += 1
                best = max(best, run)
            } else if diff > 1 {
                run = 1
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
    public var fajrAlarmOffsetMinutes: Int // e.g. 0 (at Adhan), -15 (15m before), +10 (10m after)
    public var suhoorAlarmEnabled: Bool
    public var suhoorOffsetMinutesBeforeFajr: Int // e.g. 45 min before Fajr
    public var tahajjudAlarmEnabled: Bool
    public var extraPrayerAlarms: Set<Prayer> // Pro Silent-Mode alarms for Dhuhr/Asr/Maghrib/Isha
    public var prayerReminderNotifications: Set<Prayer> // Free local notification reminders
    public var alarmTone: AlarmTone
    public var wakeMission: WakeMissionType
    public var registeredBarcodeValue: String?
    public var failsafeReRingEnabled: Bool
    public var ramadanModeEnabled: Bool
    public var streakFreezeEnabled: Bool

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
        streakFreezeEnabled: Bool = true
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
