import Foundation

/// 100% on-device NOAA / Meeus astronomical calculation engine for Islamic prayer times,
/// Qibla great-circle bearing & distance, and Ramadan 1448 AH (2027) Suhoor/Iftar intervals.
/// Coordinates are consumed exclusively in-memory and never transmitted off-device.
public struct PrayerEngine: Sendable {
    public static let kaabaLatitude: Double = 21.422487
    public static let kaabaLongitude: Double = 39.826206
    private static let earthRadiusKm: Double = 6_371.0088

    public init() {}

    /// Computes all 5 daily prayers plus Sunrise, Dhuha, Islamic Midnight, and Last Third of Night
    /// for the local calendar date of `date` in `timeZone`.
    public func schedule(
        for date: Date,
        location: PrayerLocation,
        method: CalculationMethod = .isna,
        madhhab: AsrMadhhab = .shafi,
        highLatitudeRule: HighLatitudeRule = .middleOfTheNight,
        adjustments: PrayerAdjustments = .zero,
        timeZone: TimeZone = .current
    ) -> PrayerSchedule {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 12
        let day = comps.day ?? 5

        let jd0 = julianDay(year: year, month: month, day: day)
        let lat = location.latitude
        let lon = location.longitude

        // Base UT solar transit (Dhuhr) with 2-step iterative refinement
        var dhuhrUT = solarTransitUT(jd0: jd0, longitude: lon, guessHours: 12.0 - lon / 15.0)
        dhuhrUT = solarTransitUT(jd0: jd0, longitude: lon, guessHours: dhuhrUT)

        // Sunrise & Sunset (-0.8333 deg accounts for atmospheric refraction + solar radius)
        let sunriseUT = solveAltitudeUT(
            jd0: jd0,
            latitude: lat,
            longitude: lon,
            altitudeDegrees: -0.8333,
            isMorning: true,
            fallbackBaseUT: dhuhrUT - 6.0
        ) ?? (dhuhrUT - 6.0)

        let sunsetUT = solveAltitudeUT(
            jd0: jd0,
            latitude: lat,
            longitude: lon,
            altitudeDegrees: -0.8333,
            isMorning: false,
            fallbackBaseUT: dhuhrUT + 6.0
        ) ?? (dhuhrUT + 6.0)

        // Next day's sunrise for precise night length (Midnight / Last Third / High-Latitude rules)
        let nextDayJD0 = jd0 + 1.0
        let nextDhuhrUT = solarTransitUT(jd0: nextDayJD0, longitude: lon, guessHours: 12.0 - lon / 15.0)
        let nextSunriseUT = (solveAltitudeUT(
            jd0: nextDayJD0,
            latitude: lat,
            longitude: lon,
            altitudeDegrees: -0.8333,
            isMorning: true,
            fallbackBaseUT: nextDhuhrUT - 6.0
        ) ?? (nextDhuhrUT - 6.0)) + 24.0

        let nightHours = max(1.0, nextSunriseUT - sunsetUT)

        // Fajr
        let rawFajrUT = solveAltitudeUT(
            jd0: jd0,
            latitude: lat,
            longitude: lon,
            altitudeDegrees: -method.fajrAngle,
            isMorning: true,
            fallbackBaseUT: sunriseUT - 1.5
        )
        let fajrUT = applyHighLatitudeMorning(
            calculatedUT: rawFajrUT,
            sunriseUT: sunriseUT,
            nightHours: nightHours,
            angle: method.fajrAngle,
            rule: highLatitudeRule
        )

        // Asr (shadow length = factor + tan(|lat - decl|))
        let asrUT = solveAsrUT(
            jd0: jd0,
            latitude: lat,
            longitude: lon,
            shadowFactor: madhhab.shadowFactor,
            dhuhrUT: dhuhrUT
        )

        // Maghrib (at astronomical sunset)
        let maghribUT = sunsetUT

        // Isha
        let ishaUT: Double
        if let intervalMinutes = method.ishaIntervalMinutes {
            let effectiveInterval = isRamadan(date: date, timeZone: timeZone) ? 120.0 : intervalMinutes
            ishaUT = maghribUT + (effectiveInterval / 60.0)
        } else {
            let ishaAngle = method.ishaAngle ?? 15.0
            let rawIshaUT = solveAltitudeUT(
                jd0: jd0,
                latitude: lat,
                longitude: lon,
                altitudeDegrees: -ishaAngle,
                isMorning: false,
                fallbackBaseUT: maghribUT + 1.5
            )
            ishaUT = applyHighLatitudeEvening(
                calculatedUT: rawIshaUT,
                sunsetUT: maghribUT,
                nightHours: nightHours,
                angle: ishaAngle,
                rule: highLatitudeRule
            )
        }

        // Convert UT hours relative to jd0 into exact UTC Dates + manual adjustments
        let fajrDate = dateFromUT(jd0: jd0, utHours: fajrUT).addingTimeInterval(Double(adjustments.fajr) * 60)
        let sunriseDate = dateFromUT(jd0: jd0, utHours: sunriseUT).addingTimeInterval(Double(adjustments.sunrise) * 60)
        let dhuhaDate = sunriseDate.addingTimeInterval(15 * 60)
        // Standard 1-minute safety buffer past exact zenith for Dhuhr
        let dhuhrDate = dateFromUT(jd0: jd0, utHours: dhuhrUT).addingTimeInterval(Double(adjustments.dhuhr + 1) * 60)
        let asrDate = dateFromUT(jd0: jd0, utHours: asrUT).addingTimeInterval(Double(adjustments.asr) * 60)
        let maghribDate = dateFromUT(jd0: jd0, utHours: maghribUT).addingTimeInterval(Double(adjustments.maghrib) * 60)
        let ishaDate = dateFromUT(jd0: jd0, utHours: ishaUT).addingTimeInterval(Double(adjustments.isha) * 60)

        let nextFajrUT = (solveAltitudeUT(
            jd0: nextDayJD0,
            latitude: lat,
            longitude: lon,
            altitudeDegrees: -method.fajrAngle,
            isMorning: true,
            fallbackBaseUT: nextSunriseUT - 24.0 - 1.5
        ) ?? (nextSunriseUT - 24.0 - 1.5)) + 24.0
        let islamicNightHours = max(1.0, nextFajrUT - maghribUT)
        let midnightDate = dateFromUT(jd0: jd0, utHours: maghribUT + islamicNightHours / 2.0)
        let lastThirdDate = dateFromUT(jd0: jd0, utHours: nextFajrUT - islamicNightHours / 3.0)

        let localStartOfDay = calendar.startOfDay(for: date)

        return PrayerSchedule(
            date: localStartOfDay,
            fajr: fajrDate,
            sunrise: sunriseDate,
            dhuha: dhuhaDate,
            dhuhr: dhuhrDate,
            asr: asrDate,
            maghrib: maghribDate,
            isha: ishaDate,
            midnight: midnightDate,
            lastThirdOfNight: lastThirdDate,
            location: location,
            method: method,
            madhhab: madhhab
        )
    }

    /// Returns the next upcoming prayer across today and tomorrow.
    public func nextPrayer(
        after now: Date,
        location: PrayerLocation,
        method: CalculationMethod = .isna,
        madhhab: AsrMadhhab = .shafi,
        highLatitudeRule: HighLatitudeRule = .middleOfTheNight,
        adjustments: PrayerAdjustments = .zero,
        timeZone: TimeZone = .current
    ) -> (entry: PrayerEntry, today: PrayerSchedule, tomorrow: PrayerSchedule) {
        let today = schedule(
            for: now,
            location: location,
            method: method,
            madhhab: madhhab,
            highLatitudeRule: highLatitudeRule,
            adjustments: adjustments,
            timeZone: timeZone
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        let tomorrow = schedule(
            for: tomorrowDate,
            location: location,
            method: method,
            madhhab: madhhab,
            highLatitudeRule: highLatitudeRule,
            adjustments: adjustments,
            timeZone: timeZone
        )
        if let upcomingToday = today.nextPrayer(after: now) {
            return (upcomingToday, today, tomorrow)
        }
        return (PrayerEntry(prayer: .fajr, time: tomorrow.fajr), today, tomorrow)
    }

    /// Computes Ramadan Suhoor / Iftar countdown state for any timestamp.
    /// Ramadan 1448 AH starts Monday, Feb 8, 2027 (astronomical crescent visibility).
    public func ramadanCountdown(
        at now: Date,
        today: PrayerSchedule,
        tomorrow: PrayerSchedule,
        timeZone: TimeZone = .current
    ) -> RamadanCountdownState {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let ramadanStart = calendar.date(from: DateComponents(year: 2027, month: 2, day: 8)) ?? now
        let startOfToday = calendar.startOfDay(for: now)
        let dayDiff = calendar.dateComponents([.day], from: ramadanStart, to: startOfToday).day ?? 0

        let ramadanDay: Int? = (0..<30).contains(dayDiff) ? (dayDiff + 1) : nil
        let daysUntil = max(0, calendar.dateComponents([.day], from: startOfToday, to: ramadanStart).day ?? 0)

        if now < today.fajr {
            let yesterdayMaghrib = today.maghrib.addingTimeInterval(-86_400)
            return RamadanCountdownState(
                phase: .suhoorCountdown,
                windowStart: yesterdayMaghrib,
                windowEnd: today.fajr,
                ramadanDayNumber: ramadanDay,
                daysUntilRamadan2027: daysUntil
            )
        } else if now < today.maghrib {
            return RamadanCountdownState(
                phase: .iftarCountdown,
                windowStart: today.fajr,
                windowEnd: today.maghrib,
                ramadanDayNumber: ramadanDay,
                daysUntilRamadan2027: daysUntil
            )
        } else {
            return RamadanCountdownState(
                phase: .suhoorCountdown,
                windowStart: today.maghrib,
                windowEnd: tomorrow.fajr,
                ramadanDayNumber: ramadanDay,
                daysUntilRamadan2027: daysUntil
            )
        }
    }

    public func isRamadan(date: Date, timeZone: TimeZone = .current) -> Bool {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = timeZone
        return hijri.component(.month, from: date) == 9
    }

    // MARK: - Qibla Great-Circle Bearing & Distance

    /// True-north forward azimuth from `(latitude, longitude)` to the Kaaba in degrees `[0, 360)`.
    public static func qiblaBearing(latitude: Double, longitude: Double) -> Double {
        let lat1 = degreesToRadians(latitude)
        let lat2 = degreesToRadians(kaabaLatitude)
        let dLon = degreesToRadians(kaabaLongitude - longitude)

        let y = sin(dLon)
        let x = cos(lat1) * tan(lat2) - sin(lat1) * cos(dLon)
        let raw = radiansToDegrees(atan2(y, x))
        return normalizeDegrees(raw)
    }

    /// Great-circle distance to the Kaaba in kilometers.
    public static func distanceToKaabaKm(latitude: Double, longitude: Double) -> Double {
        let lat1 = degreesToRadians(latitude)
        let lat2 = degreesToRadians(kaabaLatitude)
        let dLat = degreesToRadians(kaabaLatitude - latitude)
        let dLon = degreesToRadians(kaabaLongitude - longitude)

        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(max(0, 1 - a)))
        return earthRadiusKm * c
    }

    // MARK: - Astronomical Core (NOAA / USNO Low-Precision Solar Ephemeris)

    private struct SolarCoordinates {
        let declinationDegrees: Double
        let equationOfTimeHours: Double
    }

    /// Julian Day at 00:00 UT for the given Gregorian year, month, day.
    private func julianDay(year: Int, month: Int, day: Int) -> Double {
        var y = year
        var m = month
        if m <= 2 {
            y -= 1
            m += 12
        }
        let a = floor(Double(y) / 100.0)
        let b = 2.0 - a + floor(a / 4.0)
        return floor(365.25 * Double(y + 4716))
            + floor(30.6001 * Double(m + 1))
            + Double(day) + b - 1524.5
    }

    private func solarCoordinates(atJulianDay jd: Double) -> SolarCoordinates {
        let d = jd - 2_451_545.0
        let g = normalizeDegrees(357.529 + 0.98560028 * d)
        let q = normalizeDegrees(280.459 + 0.98564736 * d)
        let gRad = Self.degreesToRadians(g)
        let l = normalizeDegrees(q + 1.915 * sin(gRad) + 0.020 * sin(2.0 * gRad))
        let lRad = Self.degreesToRadians(l)
        let e = 23.439 - 0.00000036 * d
        let eRad = Self.degreesToRadians(e)

        let decl = Self.radiansToDegrees(asin(sin(eRad) * sin(lRad)))
        let raHours = Self.radiansToDegrees(atan2(cos(eRad) * sin(lRad), cos(lRad))) / 15.0
        let normalizedRA = normalizeHours(raHours)
        var eqt = (q / 15.0) - normalizedRA
        if eqt > 12.0 { eqt -= 24.0 }
        if eqt < -12.0 { eqt += 24.0 }

        return SolarCoordinates(declinationDegrees: decl, equationOfTimeHours: eqt)
    }

    private func solarTransitUT(jd0: Double, longitude: Double, guessHours: Double) -> Double {
        let coords = solarCoordinates(atJulianDay: jd0 + guessHours / 24.0)
        return 12.0 - coords.equationOfTimeHours - (longitude / 15.0)
    }

    private func solveAltitudeUT(
        jd0: Double,
        latitude: Double,
        longitude: Double,
        altitudeDegrees: Double,
        isMorning: Bool,
        fallbackBaseUT: Double
    ) -> Double? {
        var ut = fallbackBaseUT
        for _ in 0..<2 {
            let coords = solarCoordinates(atJulianDay: jd0 + ut / 24.0)
            let latRad = Self.degreesToRadians(latitude)
            let declRad = Self.degreesToRadians(coords.declinationDegrees)
            let altRad = Self.degreesToRadians(altitudeDegrees)

            let denom = cos(latRad) * cos(declRad)
            guard abs(denom) > 1e-9 else { return nil }

            let cosH = (sin(altRad) - sin(latRad) * sin(declRad)) / denom
            guard cosH >= -1.0 && cosH <= 1.0 else { return nil }

            let hourAngleHours = Self.radiansToDegrees(acos(cosH)) / 15.0
            let transitUT = 12.0 - coords.equationOfTimeHours - (longitude / 15.0)
            ut = isMorning ? (transitUT - hourAngleHours) : (transitUT + hourAngleHours)
        }
        return ut
    }

    private func solveAsrUT(
        jd0: Double,
        latitude: Double,
        longitude: Double,
        shadowFactor: Double,
        dhuhrUT: Double
    ) -> Double {
        var ut = dhuhrUT + 3.0
        for _ in 0..<2 {
            let coords = solarCoordinates(atJulianDay: jd0 + ut / 24.0)
            let latDiffRad = Self.degreesToRadians(abs(latitude - coords.declinationDegrees))
            let targetAltitudeDeg = Self.radiansToDegrees(atan(1.0 / (shadowFactor + tan(latDiffRad))))

            if let refined = solveAltitudeUT(
                jd0: jd0,
                latitude: latitude,
                longitude: longitude,
                altitudeDegrees: targetAltitudeDeg,
                isMorning: false,
                fallbackBaseUT: ut
            ) {
                ut = refined
            }
        }
        return ut
    }

    private func applyHighLatitudeMorning(
        calculatedUT: Double?,
        sunriseUT: Double,
        nightHours: Double,
        angle: Double,
        rule: HighLatitudeRule
    ) -> Double {
        let portion = nightPortion(angle: angle, rule: rule) * nightHours
        let safeEarliestUT = sunriseUT - portion
        guard let calculatedUT else {
            return safeEarliestUT
        }
        if (sunriseUT - calculatedUT) > portion {
            return safeEarliestUT
        }
        return calculatedUT
    }

    private func applyHighLatitudeEvening(
        calculatedUT: Double?,
        sunsetUT: Double,
        nightHours: Double,
        angle: Double,
        rule: HighLatitudeRule
    ) -> Double {
        let portion = nightPortion(angle: angle, rule: rule) * nightHours
        let safeLatestUT = sunsetUT + portion
        guard let calculatedUT else {
            return safeLatestUT
        }
        if (calculatedUT - sunsetUT) > portion {
            return safeLatestUT
        }
        return calculatedUT
    }

    private func nightPortion(angle: Double, rule: HighLatitudeRule) -> Double {
        switch rule {
        case .middleOfTheNight: 0.5
        case .seventhOfTheNight: 1.0 / 7.0
        case .twilightAngle: angle / 60.0
        }
    }

    private func dateFromUT(jd0: Double, utHours: Double) -> Date {
        let jd = jd0 + (utHours / 24.0)
        let unixSeconds = (jd - 2_440_587.5) * 86_400.0
        return Date(timeIntervalSince1970: unixSeconds)
    }

    private static func degreesToRadians(_ deg: Double) -> Double { deg * .pi / 180.0 }
    private static func radiansToDegrees(_ rad: Double) -> Double { rad * 180.0 / .pi }

    private static func normalizeDegrees(_ angle: Double) -> Double {
        let mod = angle.truncatingRemainder(dividingBy: 360.0)
        return mod < 0 ? mod + 360.0 : mod
    }

    private func normalizeDegrees(_ angle: Double) -> Double {
        Self.normalizeDegrees(angle)
    }

    private func normalizeHours(_ hours: Double) -> Double {
        let mod = hours.truncatingRemainder(dividingBy: 24.0)
        return mod < 0 ? mod + 24.0 : mod
    }
}

// MARK: - Dynamic Fajr Bedtime & Sleep-Cycle Calculator

public struct FajrBedtimeOption: Identifiable, Hashable, Sendable {
    public var id: Int { cycles }
    public let cycles: Int
    public let bedtime: Date
    public let sleepHoursLabel: String

    public init(cycles: Int, bedtime: Date, sleepHoursLabel: String) {
        self.cycles = cycles
        self.bedtime = bedtime
        self.sleepHoursLabel = sleepHoursLabel
    }
}

public enum FajrBedtimeCalculator {
    /// Computes ideal bedtime working backward from `fajrAlarmTime` in 90-minute sleep cycles
    /// plus a default 15-minute fall-asleep buffer.
    public static func bedtime(
        forFajrAlarm fajrAlarmTime: Date,
        cycles: Int = 5,
        windDownBufferMinutes: Int = 15
    ) -> Date {
        let clampedCycles = min(max(cycles, 3), 7)
        let totalMinutes = clampedCycles * 90 + max(0, windDownBufferMinutes)
        return fajrAlarmTime.addingTimeInterval(-Double(totalMinutes) * 60)
    }

    public static func options(
        forFajrAlarm fajrAlarmTime: Date,
        windDownBufferMinutes: Int = 15
    ) -> [FajrBedtimeOption] {
        [
            FajrBedtimeOption(
                cycles: 6,
                bedtime: bedtime(forFajrAlarm: fajrAlarmTime, cycles: 6, windDownBufferMinutes: windDownBufferMinutes),
                sleepHoursLabel: "9h"
            ),
            FajrBedtimeOption(
                cycles: 5,
                bedtime: bedtime(forFajrAlarm: fajrAlarmTime, cycles: 5, windDownBufferMinutes: windDownBufferMinutes),
                sleepHoursLabel: "7.5h"
            ),
            FajrBedtimeOption(
                cycles: 4,
                bedtime: bedtime(forFajrAlarm: fajrAlarmTime, cycles: 4, windDownBufferMinutes: windDownBufferMinutes),
                sleepHoursLabel: "6h"
            )
        ]
    }
}

// MARK: - Offline Hijri Calendar, Friday Jumu'ah & Sunnah Fasting Helper

public enum IslamicCalendarHelper {
    private static let monthNames = [
        "Muharram", "Safar", "Rabi I", "Rabi II",
        "Jumada I", "Jumada II", "Rajab", "Sha'ban",
        "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah"
    ]

    public static func hijriComponents(
        for date: Date,
        dayOffset: Int = 0,
        timeZone: TimeZone = .current
    ) -> (day: Int, month: Int, year: Int, monthName: String) {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = timeZone
        let adjusted = greg.date(byAdding: .day, value: dayOffset, to: date) ?? date

        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = timeZone
        let comps = hijri.dateComponents([.day, .month, .year], from: adjusted)
        let day = comps.day ?? 1
        let month = min(max(comps.month ?? 1, 1), 12)
        let year = comps.year ?? 1448
        return (day, month, year, monthNames[month - 1])
    }

    public static func hijriDateString(
        for date: Date,
        dayOffset: Int = 0,
        timeZone: TimeZone = .current
    ) -> String {
        let c = hijriComponents(for: date, dayOffset: dayOffset, timeZone: timeZone)
        return "\(c.day) \(c.monthName) \(c.year)"
    }

    public static func isFriday(_ date: Date, timeZone: TimeZone = .current) -> Bool {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = timeZone
        return greg.component(.weekday, from: date) == 6
    }

    /// Detects year-round voluntary Sunnah fasting days (Monday, Thursday, and Ayyam al-Bid 13/14/15 Hijri),
    /// excluding Eid al-Fitr (1 Shawwal) and Eid al-Adha / Tashriq (10–13 Dhu al-Hijjah) and Ramadan itself.
    public static func sunnahFastReason(
        for date: Date,
        dayOffset: Int = 0,
        timeZone: TimeZone = .current
    ) -> String? {
        let hijri = hijriComponents(for: date, dayOffset: dayOffset, timeZone: timeZone)
        // Skip Ramadan (obligatory), Eid al-Fitr (1 Shawwal), and Eid al-Adha / Days of Tashriq (10-13 Dhu al-Hijjah)
        if hijri.month == 9 { return nil }
        if hijri.month == 10 && hijri.day == 1 { return nil }
        if hijri.month == 12 && (10...13).contains(hijri.day) { return nil }

        if (13...15).contains(hijri.day) {
            return "White Days (\(hijri.day) \(hijri.monthName))"
        }

        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = timeZone
        let weekday = greg.component(.weekday, from: date)
        if weekday == 2 { return "Monday Sunnah Fast" }
        if weekday == 5 { return "Thursday Sunnah Fast" }
        return nil
    }

    public static func tomorrowSunnahFastReason(
        from now: Date,
        dayOffset: Int = 0,
        timeZone: TimeZone = .current
    ) -> String? {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = timeZone
        guard let tomorrow = greg.date(byAdding: .day, value: 1, to: now) else { return nil }
        return sunnahFastReason(for: tomorrow, dayOffset: dayOffset, timeZone: timeZone)
    }
}

// MARK: - Regional Calculation Auto-Detection & Onboarding Optimizer

public extension CalculationMethod {
    /// Picks the standard regional prayer calculation method automatically from coordinates
    /// so most users never need to decipher twilight angles during onboarding.
    static func recommended(forLatitude lat: Double, longitude lon: Double) -> CalculationMethod {
        // North America (US, Canada, Mexico)
        if lon >= -170 && lon <= -50 && lat >= 14 && lat <= 75 {
            return .isna
        }
        // Arabian Peninsula (Saudi Arabia, UAE, Qatar, Kuwait, Bahrain, Oman, Yemen)
        if lat >= 12 && lat <= 32.5 && lon >= 34 && lon <= 60 {
            return .ummAlQura
        }
        // South Asia (Pakistan, India, Bangladesh, Afghanistan, Sri Lanka)
        if lat >= 5 && lat <= 38 && lon > 60 && lon <= 98 {
            return .karachi
        }
        // Egypt & North / Sub-Saharan Africa
        if lat >= -35 && lat <= 37.5 && lon >= -18 && lon < 34 {
            return .egyptian
        }
        // UK, Europe, Southeast Asia & Global default
        return .mwl
    }
}

public enum FajrSleeperProfile: String, CaseIterable, Identifiable, Sendable {
    case light
    case snoozer
    case deep

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .light: "I wake up easily"
        case .snoozer: "I hit snooze too often"
        case .deep: "I sleep through alarms"
        }
    }

    public var subtitle: String {
        switch self {
        case .light: "Gentle chime and a quick check-in"
        case .snoozer: "Clear alarm plus a pre-Sunrise safety net"
        case .deep: "Stronger bell, early offset, and out-of-bed focus"
        }
    }
}

public enum FajrMainObstacle: String, CaseIterable, Identifiable, Sendable {
    case lateScrolling
    case silentMode
    case wakingAlone

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .lateScrolling: "Staying up scrolling late"
        case .silentMode: "Phone on Silent or Sleep Focus"
        case .wakingAlone: "Waking up without accountability"
        }
    }

    public var subtitle: String {
        switch self {
        case .lateScrolling: "We'll calculate your ideal bedtime and wind-down alert"
        case .silentMode: "We'll set up native alarms that break through Silent Mode"
        case .wakingAlone: "We'll get you ready for private 5 AM clubs"
        }
    }
}
