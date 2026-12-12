import AlarmKit
import Foundation

/// Metadata attached to every iOS 26 AlarmKit Fajr / Suhoor / Test alarm.
public struct FajrAlarmMetadata: AlarmMetadata, Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case fajr
        case suhoor
        case tahajjud
        case dailyPrayer
        case failsafeReRing
        case testFiveSecond

        /// Only Fajr, its 30s failsafe, and the 5s test alarm should show a Fajr Wake Mission.
        public var usesWakeMission: Bool {
            switch self {
            case .fajr, .failsafeReRing, .testFiveSecond:
                return true
            case .suhoor, .tahajjud, .dailyPrayer:
                return false
            }
        }
    }

    public var kind: Kind
    public var label: String
    public var mission: WakeMissionType
    public var prayerDateISO: String
    public var failsafeEnabled: Bool

    public init(
        kind: Kind,
        label: String,
        mission: WakeMissionType,
        prayerDateISO: String,
        failsafeEnabled: Bool
    ) {
        self.kind = kind
        self.label = label
        self.mission = mission
        self.prayerDateISO = prayerDateISO
        self.failsafeEnabled = failsafeEnabled
    }
}

/// Lightweight App Group state shared between Main App, AlarmKit AppIntents, and Widget Extension
/// so the 30-second re-ring failsafe knows immediately whether today's Wake Mission is complete.
public enum SharedAlarmStateStore {
    private static let missionCompletedDateKey = "fajrclub.alarm.missionCompletedDateISO"
    private static let pendingMissionTriggerKey = "fajrclub.alarm.pendingMissionTrigger"
    private static let pendingMissionTriggeredAtKey = "fajrclub.alarm.pendingMissionTriggeredAt"
    private static let pendingMissionTypeKey = "fajrclub.alarm.pendingMissionType"
    private static let activeFailsafeAlarmIDKey = "fajrclub.alarm.activeFailsafeAlarmID"
    private static let failsafeEnabledKey = "fajrclub.alarm.failsafeEnabled"
    private static let failsafeRetryCountKey = "fajrclub.alarm.failsafeRetryCount"
    private static let failsafeRetryDateISOKey = "fajrclub.alarm.failsafeRetryDateISO"
    private static let selectedAlarmToneKey = "fajrclub.alarm.selectedTone"

    public static func isoDayString(for date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public static var isFailsafeEnabled: Bool {
        get {
            if AppConstants.sharedDefaults.object(forKey: failsafeEnabledKey) == nil {
                return true
            }
            return AppConstants.sharedDefaults.bool(forKey: failsafeEnabledKey)
        }
        set {
            AppConstants.sharedDefaults.set(newValue, forKey: failsafeEnabledKey)
        }
    }

    public static var selectedAlarmTone: AlarmTone {
        get {
            guard let raw = AppConstants.sharedDefaults.string(forKey: selectedAlarmToneKey),
                  let tone = AlarmTone(rawValue: raw) else {
                return .dawnHorizon
            }
            return tone
        }
        set {
            AppConstants.sharedDefaults.set(newValue.rawValue, forKey: selectedAlarmToneKey)
        }
    }

    public static var pendingMissionTrigger: Bool {
        get { AppConstants.sharedDefaults.bool(forKey: pendingMissionTriggerKey) }
        set {
            AppConstants.sharedDefaults.set(newValue, forKey: pendingMissionTriggerKey)
            if newValue {
                AppConstants.sharedDefaults.set(Date.now.timeIntervalSince1970, forKey: pendingMissionTriggeredAtKey)
            } else {
                AppConstants.sharedDefaults.removeObject(forKey: pendingMissionTriggeredAtKey)
            }
        }
    }

    public static var pendingMissionTriggeredAt: Date? {
        get {
            let epoch = AppConstants.sharedDefaults.double(forKey: pendingMissionTriggeredAtKey)
            return epoch > 0 ? Date(timeIntervalSince1970: epoch) : nil
        }
        set {
            if let newValue {
                AppConstants.sharedDefaults.set(newValue.timeIntervalSince1970, forKey: pendingMissionTriggeredAtKey)
            } else {
                AppConstants.sharedDefaults.removeObject(forKey: pendingMissionTriggeredAtKey)
            }
        }
    }

    /// Returns `true` only if a pending Wake Mission trigger was recorded recently (default 90 min),
    /// preventing a stale morning Fajr trigger from popping open hours later (e.g. at Dhuhr).
    public static func hasFreshPendingMissionTrigger(
        now: Date = .now,
        maxAgeSeconds: TimeInterval = 90 * 60
    ) -> Bool {
        guard pendingMissionTrigger else { return false }
        guard let triggeredAt = pendingMissionTriggeredAt else { return false }
        let age = now.timeIntervalSince(triggeredAt)
        return age >= -60 && age <= maxAgeSeconds
    }

    public static var pendingMissionType: WakeMissionType {
        get {
            guard let raw = AppConstants.sharedDefaults.string(forKey: pendingMissionTypeKey),
                  let mission = WakeMissionType(rawValue: raw) else {
                return .morningDhikr
            }
            return mission
        }
        set {
            AppConstants.sharedDefaults.set(newValue.rawValue, forKey: pendingMissionTypeKey)
        }
    }

    public static var activeFailsafeAlarmID: UUID? {
        get {
            guard let raw = AppConstants.sharedDefaults.string(forKey: activeFailsafeAlarmIDKey) else {
                return nil
            }
            return UUID(uuidString: raw)
        }
        set {
            AppConstants.sharedDefaults.set(newValue?.uuidString, forKey: activeFailsafeAlarmIDKey)
        }
    }

    /// Date-scoped retry counter so hitting the 3-retry safety cap on one morning
    /// never disables the 30-second failsafe on future days.
    public static func failsafeRetryCount(forDateISO dateISO: String) -> Int {
        guard AppConstants.sharedDefaults.string(forKey: failsafeRetryDateISOKey) == dateISO else {
            return 0
        }
        return AppConstants.sharedDefaults.integer(forKey: failsafeRetryCountKey)
    }

    @discardableResult
    public static func incrementFailsafeRetryCount(forDateISO dateISO: String) -> Int {
        let next = failsafeRetryCount(forDateISO: dateISO) + 1
        AppConstants.sharedDefaults.set(dateISO, forKey: failsafeRetryDateISOKey)
        AppConstants.sharedDefaults.set(next, forKey: failsafeRetryCountKey)
        return next
    }

    public static func isMissionCompleted(forDateISO dateISO: String) -> Bool {
        AppConstants.sharedDefaults.string(forKey: missionCompletedDateKey) == dateISO
    }

    public static func markMissionCompleted(forDateISO dateISO: String = isoDayString()) {
        AppConstants.sharedDefaults.set(dateISO, forKey: missionCompletedDateKey)
        pendingMissionTrigger = false
        AppConstants.sharedDefaults.set(0, forKey: failsafeRetryCountKey)
        AppConstants.sharedDefaults.removeObject(forKey: failsafeRetryDateISOKey)
        activeFailsafeAlarmID = nil
    }

    public static func resetMissionCompletionForTesting() {
        AppConstants.sharedDefaults.removeObject(forKey: missionCompletedDateKey)
        AppConstants.sharedDefaults.set(0, forKey: failsafeRetryCountKey)
        AppConstants.sharedDefaults.removeObject(forKey: failsafeRetryDateISOKey)
    }
}
