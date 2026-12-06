import ActivityKit
import Foundation

/// Shared ActivityKit attributes for FajrClub Lock Screen & Dynamic Island Live Activities.
/// Supports both standard Next-Prayer countdown and Ramadan Suhoor/Iftar fasting progress bar.
public struct FajrActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var nextPrayerName: String
        public var nextPrayerArabic: String
        public var nextPrayerSymbol: String
        public var nextPrayerTime: Date
        public var windowStartTime: Date
        public var fajrStreak: Int
        public var ramadanModeEnabled: Bool
        public var ramadanPhaseLabel: String
        public var ramadanWindowStart: Date
        public var ramadanWindowEnd: Date
        public var ramadanDayNumber: Int?
        public var fajrAlarmArmed: Bool

        public init(
            nextPrayerName: String,
            nextPrayerArabic: String,
            nextPrayerSymbol: String,
            nextPrayerTime: Date,
            windowStartTime: Date,
            fajrStreak: Int,
            ramadanModeEnabled: Bool,
            ramadanPhaseLabel: String,
            ramadanWindowStart: Date,
            ramadanWindowEnd: Date,
            ramadanDayNumber: Int?,
            fajrAlarmArmed: Bool
        ) {
            self.nextPrayerName = nextPrayerName
            self.nextPrayerArabic = nextPrayerArabic
            self.nextPrayerSymbol = nextPrayerSymbol
            self.nextPrayerTime = nextPrayerTime
            self.windowStartTime = windowStartTime
            self.fajrStreak = fajrStreak
            self.ramadanModeEnabled = ramadanModeEnabled
            self.ramadanPhaseLabel = ramadanPhaseLabel
            self.ramadanWindowStart = ramadanWindowStart
            self.ramadanWindowEnd = ramadanWindowEnd
            self.ramadanDayNumber = ramadanDayNumber
            self.fajrAlarmArmed = fajrAlarmArmed
        }
    }

    public var cityName: String
    public var calculationMethodShortName: String

    public init(cityName: String, calculationMethodShortName: String) {
        self.cityName = cityName
        self.calculationMethodShortName = calculationMethodShortName
    }
}
