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

    /// Recomputes today's and tomorrow's astronomical schedules locally if the stored
    /// snapshot is from a previous calendar day (prevents widgets from counting up past Fajr).
    public func refreshed(for now: Date, engine: PrayerEngine = PrayerEngine(), calendar: Calendar = .current) -> SharedScheduleSnapshot {
        if calendar.isDate(schedule.date, inSameDayAs: now) && now < tomorrowFajr {
            return self
        }
        let computed = engine.nextPrayer(
            after: now,
            location: schedule.location,
            method: schedule.method,
            madhhab: schedule.madhhab
        )
        let sameDay = calendar.isDate(schedule.date, inSameDayAs: now)
        return SharedScheduleSnapshot(
            generatedAt: now,
            schedule: computed.today,
            tomorrowFajr: computed.tomorrow.fajr,
            fajrStreak: fajrStreak,
            completedPrayersToday: sameDay ? completedPrayersToday : [],
            fajrAlarmArmed: fajrAlarmArmed,
            fajrAlarmTime: computed.tomorrow.fajr,
            ramadanModeEnabled: ramadanModeEnabled
        )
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
