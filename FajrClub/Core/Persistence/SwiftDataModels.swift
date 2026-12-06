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
    public static func currentFajrStreak(
        logsByISO: [String: DailyPrayerLog],
        today: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        var streak = 0
        var cursor = calendar.startOfDay(for: today)

        let todayISO = SharedAlarmStateStore.isoDayString(for: cursor)
        if logsByISO[todayISO]?.fajrCompleted == true {
            streak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        } else {
            // If Fajr hasn't been logged yet today, check yesterday to preserve active streak
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }

        while true {
            let iso = SharedAlarmStateStore.isoDayString(for: cursor)
            if logsByISO[iso]?.fajrCompleted == true {
                streak += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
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
    public var wakeMission: WakeMissionType
    public var failsafeReRingEnabled: Bool
    public var ramadanModeEnabled: Bool
    public var salahShieldWaitlistOptIn: Bool

    public init(
        hasCompletedOnboarding: Bool = false,
        displayName: String = "Fahmil",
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
        wakeMission: WakeMissionType = .morningDhikr,
        failsafeReRingEnabled: Bool = true,
        ramadanModeEnabled: Bool = true,
        salahShieldWaitlistOptIn: Bool = false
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
        self.wakeMission = wakeMission
        self.failsafeReRingEnabled = failsafeReRingEnabled
        self.ramadanModeEnabled = ramadanModeEnabled
        self.salahShieldWaitlistOptIn = salahShieldWaitlistOptIn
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
    }
}
