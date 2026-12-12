import Foundation

public enum Prayer: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case fajr
    case dhuhr
    case asr
    case maghrib
    case isha

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fajr: "Fajr"
        case .dhuhr: "Dhuhr"
        case .asr: "Asr"
        case .maghrib: "Maghrib"
        case .isha: "Isha"
        }
    }

    public var arabicName: String {
        switch self {
        case .fajr: "الفجر"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .fajr: "sunrise"
        case .dhuhr: "sun.max"
        case .asr: "sun.min"
        case .maghrib: "sunset"
        case .isha: "moon"
        }
    }

    public var tagline: String {
        switch self {
        case .fajr: "Dawn"
        case .dhuhr: "Midday"
        case .asr: "Afternoon"
        case .maghrib: "Sunset"
        case .isha: "Night"
        }
    }
}

public enum CalculationMethod: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case isna
    case mwl
    case ummAlQura
    case egyptian
    case karachi
    case moonsighting

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .isna: "ISNA (North America)"
        case .mwl: "Muslim World League"
        case .ummAlQura: "Umm al-Qura (Makkah)"
        case .egyptian: "Egyptian General Authority"
        case .karachi: "Karachi (Univ. of Islamic Sciences)"
        case .moonsighting: "Moonsighting Committee"
        }
    }

    public var shortName: String {
        switch self {
        case .isna: "ISNA"
        case .mwl: "MWL"
        case .ummAlQura: "Umm al-Qura"
        case .egyptian: "Egyptian"
        case .karachi: "Karachi"
        case .moonsighting: "Moonsighting"
        }
    }

    public var fajrAngle: Double {
        switch self {
        case .isna: 15.0
        case .mwl: 18.0
        case .ummAlQura: 18.5
        case .egyptian: 19.5
        case .karachi: 18.0
        case .moonsighting: 18.0
        }
    }

    /// Angle below horizon for Isha, or nil if interval-based after Maghrib.
    public var ishaAngle: Double? {
        switch self {
        case .isna: 15.0
        case .mwl: 17.0
        case .ummAlQura: nil
        case .egyptian: 17.5
        case .karachi: 18.0
        case .moonsighting: 18.0
        }
    }

    /// Fixed minutes after Maghrib (used by Umm al-Qura: 90 min, or 120 min in Ramadan).
    public var ishaIntervalMinutes: Double? {
        switch self {
        case .ummAlQura: 90.0
        default: nil
        }
    }

    public var subtitle: String {
        switch self {
        case .isna: "Fajr 15°, Isha 15° · North America"
        case .mwl: "Fajr 18°, Isha 17° · Europe & global"
        case .ummAlQura: "Fajr 18.5°, Isha +90m · Arabian Peninsula"
        case .egyptian: "Fajr 19.5°, Isha 17.5° · Africa & Middle East"
        case .karachi: "Fajr 18°, Isha 18° · South Asia"
        case .moonsighting: "Fajr 18°, Isha 18° · High latitudes"
        }
    }
}

public enum AsrMadhhab: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case shafi
    case hanafi

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .shafi: "Standard (Shafi'i, Maliki, Hanbali)"
        case .hanafi: "Hanafi"
        }
    }

    public var shortName: String {
        switch self {
        case .shafi: "Standard"
        case .hanafi: "Hanafi"
        }
    }

    public var shadowFactor: Double {
        switch self {
        case .shafi: 1.0
        case .hanafi: 2.0
        }
    }
}

public enum HighLatitudeRule: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case middleOfTheNight
    case seventhOfTheNight
    case twilightAngle

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .middleOfTheNight: "Middle of the Night"
        case .seventhOfTheNight: "Seventh of the Night"
        case .twilightAngle: "Twilight Angle"
        }
    }
}

public struct PrayerAdjustments: Codable, Hashable, Sendable {
    public var fajr: Int
    public var sunrise: Int
    public var dhuhr: Int
    public var asr: Int
    public var maghrib: Int
    public var isha: Int

    public init(
        fajr: Int = 0,
        sunrise: Int = 0,
        dhuhr: Int = 0,
        asr: Int = 0,
        maghrib: Int = 0,
        isha: Int = 0
    ) {
        self.fajr = fajr
        self.sunrise = sunrise
        self.dhuhr = dhuhr
        self.asr = asr
        self.maghrib = maghrib
        self.isha = isha
    }

    public static let zero = PrayerAdjustments()

    public func minutes(for prayer: Prayer) -> Int {
        switch prayer {
        case .fajr: fajr
        case .dhuhr: dhuhr
        case .asr: asr
        case .maghrib: maghrib
        case .isha: isha
        }
    }
}

public struct PrayerLocation: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(cityName)-\(latitude)-\(longitude)" }
    public var latitude: Double
    public var longitude: Double
    public var cityName: String
    public var isFallback: Bool

    public init(latitude: Double, longitude: Double, cityName: String, isFallback: Bool = false) {
        self.latitude = latitude
        self.longitude = longitude
        self.cityName = cityName
        self.isFallback = isFallback
    }

    public static let chapelHill = PrayerLocation(
        latitude: 35.9132,
        longitude: -79.0558,
        cityName: "Chapel Hill, NC",
        isFallback: true
    )

    public static let charlotte = PrayerLocation(
        latitude: 35.2271,
        longitude: -80.8431,
        cityName: "Charlotte, NC",
        isFallback: false
    )

    public static let newYork = PrayerLocation(
        latitude: 40.7128,
        longitude: -74.0060,
        cityName: "New York, NY",
        isFallback: false
    )

    public static let chicago = PrayerLocation(
        latitude: 41.8781,
        longitude: -87.6298,
        cityName: "Chicago, IL",
        isFallback: false
    )

    public static let toronto = PrayerLocation(
        latitude: 43.6532,
        longitude: -79.3832,
        cityName: "Toronto, ON",
        isFallback: false
    )

    public static let london = PrayerLocation(
        latitude: 51.5074,
        longitude: -0.1278,
        cityName: "London, UK",
        isFallback: false
    )

    public static let makkah = PrayerLocation(
        latitude: 21.4225,
        longitude: 39.8262,
        cityName: "Makkah, SA",
        isFallback: false
    )

    public static let presetCities: [PrayerLocation] = [
        .chapelHill,
        .charlotte,
        .newYork,
        .chicago,
        .toronto,
        .london,
        .makkah
    ]
}

public struct PrayerEntry: Identifiable, Hashable, Sendable {
    public var id: Prayer { prayer }
    public let prayer: Prayer
    public let time: Date

    public init(prayer: Prayer, time: Date) {
        self.prayer = prayer
        self.time = time
    }
}

public struct PrayerSchedule: Codable, Hashable, Sendable {
    public let date: Date
    public let fajr: Date
    public let sunrise: Date
    public let dhuha: Date
    public let dhuhr: Date
    public let asr: Date
    public let maghrib: Date
    public let isha: Date
    public let midnight: Date
    public let lastThirdOfNight: Date
    public let location: PrayerLocation
    public let method: CalculationMethod
    public let madhhab: AsrMadhhab

    public init(
        date: Date,
        fajr: Date,
        sunrise: Date,
        dhuha: Date,
        dhuhr: Date,
        asr: Date,
        maghrib: Date,
        isha: Date,
        midnight: Date,
        lastThirdOfNight: Date,
        location: PrayerLocation,
        method: CalculationMethod,
        madhhab: AsrMadhhab
    ) {
        self.date = date
        self.fajr = fajr
        self.sunrise = sunrise
        self.dhuha = dhuha
        self.dhuhr = dhuhr
        self.asr = asr
        self.maghrib = maghrib
        self.isha = isha
        self.midnight = midnight
        self.lastThirdOfNight = lastThirdOfNight
        self.location = location
        self.method = method
        self.madhhab = madhhab
    }

    public var entries: [PrayerEntry] {
        [
            PrayerEntry(prayer: .fajr, time: fajr),
            PrayerEntry(prayer: .dhuhr, time: dhuhr),
            PrayerEntry(prayer: .asr, time: asr),
            PrayerEntry(prayer: .maghrib, time: maghrib),
            PrayerEntry(prayer: .isha, time: isha)
        ]
    }

    public func time(for prayer: Prayer) -> Date {
        switch prayer {
        case .fajr: fajr
        case .dhuhr: dhuhr
        case .asr: asr
        case .maghrib: maghrib
        case .isha: isha
        }
    }

    public func nextPrayer(after now: Date) -> PrayerEntry? {
        entries.first { $0.time > now }
    }

    public func currentPrayer(at now: Date) -> Prayer? {
        entries.last { $0.time <= now }?.prayer
    }
}

public enum WakeMissionType: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case none
    case tapAwake
    case morningDhikr
    case wuduCheckIn
    case barcodeScan
    case quickMath

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "None (Alarm Only)"
        case .tapAwake: "Simple Check-In"
        case .morningDhikr: "Morning Dhikr"
        case .wuduCheckIn: "Wudu Checklist"
        case .barcodeScan: "Barcode Scan"
        case .quickMath: "Quick Math"
        }
    }

    public var subtitle: String {
        switch self {
        case .none: "Standard alarm with no wake mission screen"
        case .tapAwake: "One tap to confirm you are up"
        case .morningDhikr: "Three waking remembrances"
        case .wuduCheckIn: "Step-by-step check from bed to wudu"
        case .barcodeScan: "Scan an item by the sink to turn off the alarm"
        case .quickMath: "Solve three short addition problems"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .none: "alarm"
        case .tapAwake: "hand.tap"
        case .morningDhikr: "book.closed"
        case .wuduCheckIn: "drop"
        case .barcodeScan: "barcode.viewfinder"
        case .quickMath: "plus.forwardslash.minus"
        }
    }

    public var isPro: Bool {
        self != .none && self != .tapAwake
    }
}

public enum AlarmTone: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case fajrAdhan
    case dawnHorizon
    case fajrBell
    case systemDefault

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fajrAdhan: "Adhan"
        case .dawnHorizon: "Dawn Chime"
        case .fajrBell: "Morning Bell"
        case .systemDefault: "Default"
        }
    }

    public var subtitle: String {
        switch self {
        case .fajrAdhan: "Authentic masjid call to prayer"
        case .dawnHorizon: "Soft ascending chime"
        case .fajrBell: "Clear bell for heavy sleepers"
        case .systemDefault: "Standard iOS alarm sound"
        }
    }

    public var bundledResourceName: String? {
        switch self {
        case .fajrAdhan: "fajr_adhan.caf"
        case .dawnHorizon: "dawn_horizon.caf"
        case .fajrBell: "fajr_bell.caf"
        case .systemDefault: nil
        }
    }
}

public enum RamadanPhase: String, Codable, Hashable, Sendable {
    case suhoorCountdown
    case iftarCountdown

    public var label: String {
        switch self {
        case .suhoorCountdown: "Suhoor Ends (Fajr)"
        case .iftarCountdown: "Iftar (Maghrib)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .suhoorCountdown: "Suhoor"
        case .iftarCountdown: "Iftar"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .suhoorCountdown: "moon.haze"
        case .iftarCountdown: "sunset"
        }
    }
}

public struct RamadanCountdownState: Codable, Hashable, Sendable {
    public let phase: RamadanPhase
    public let windowStart: Date
    public let windowEnd: Date
    public let ramadanDayNumber: Int?
    public let daysUntilRamadan2027: Int

    public init(
        phase: RamadanPhase,
        windowStart: Date,
        windowEnd: Date,
        ramadanDayNumber: Int?,
        daysUntilRamadan2027: Int
    ) {
        self.phase = phase
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.ramadanDayNumber = ramadanDayNumber
        self.daysUntilRamadan2027 = daysUntilRamadan2027
    }

    public func progress(at now: Date) -> Double {
        let total = windowEnd.timeIntervalSince(windowStart)
        guard total > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(windowStart)
        return min(max(elapsed / total, 0), 1)
    }
}
