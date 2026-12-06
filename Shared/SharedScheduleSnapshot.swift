import Foundation

/// App Group snapshot written by FajrClub and read by FajrClubWidgets for zero-network offline widgets.
public struct SharedScheduleSnapshot: Codable, Hashable, Sendable {
    public let generatedAt: Date
    public let schedule: PrayerSchedule
    public let tomorrowFajr: Date
    public let fajrStreak: Int
    public let completedPrayersToday: [Prayer]
    public let fajrAlarmArmed: Bool
    public let fajrAlarmTime: Date?
    public let ramadanModeEnabled: Bool

    public init(
        generatedAt: Date = .now,
        schedule: PrayerSchedule,
        tomorrowFajr: Date,
        fajrStreak: Int,
        completedPrayersToday: [Prayer],
        fajrAlarmArmed: Bool,
        fajrAlarmTime: Date?,
        ramadanModeEnabled: Bool
    ) {
        self.generatedAt = generatedAt
        self.schedule = schedule
        self.tomorrowFajr = tomorrowFajr
        self.fajrStreak = fajrStreak
        self.completedPrayersToday = completedPrayersToday
        self.fajrAlarmArmed = fajrAlarmArmed
        self.fajrAlarmTime = fajrAlarmTime
        self.ramadanModeEnabled = ramadanModeEnabled
    }

    public func nextPrayerEntry(after now: Date) -> PrayerEntry {
        if let upcoming = schedule.nextPrayer(after: now) {
            return upcoming
        }
        return PrayerEntry(prayer: .fajr, time: tomorrowFajr)
    }

    public static func fallback(now: Date = .now) -> SharedScheduleSnapshot {
        let engine = PrayerEngine()
        let result = engine.nextPrayer(after: now, location: .chapelHill, method: .isna, madhhab: .shafi)
        return SharedScheduleSnapshot(
            generatedAt: now,
            schedule: result.today,
            tomorrowFajr: result.tomorrow.fajr,
            fajrStreak: 7,
            completedPrayersToday: [.fajr],
            fajrAlarmArmed: true,
            fajrAlarmTime: result.tomorrow.fajr,
            ramadanModeEnabled: true
        )
    }
}

public enum SharedScheduleSnapshotStore {
    private static let key = "fajrclub.widget.scheduleSnapshot"

    public static func save(_ snapshot: SharedScheduleSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            AppConstants.sharedDefaults.set(data, forKey: key)
        }
    }

    public static func load() -> SharedScheduleSnapshot? {
        guard let data = AppConstants.sharedDefaults.data(forKey: key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(SharedScheduleSnapshot.self, from: data)
    }
}
