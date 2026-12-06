import XCTest
@testable import FajrClub

final class PrayerEngineTests: XCTestCase {
    private let engine = PrayerEngine()

    private func makeDate(year: Int, month: Int, day: Int, hour: Int = 12, timeZoneID: String = "America/New_York") -> (Date, TimeZone) {
        let tz = TimeZone(identifier: timeZoneID)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let date = cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        return (date, tz)
    }

    func testChapelHillISNADecember2026AccuracyAndOrdering() {
        let (date, tz) = makeDate(year: 2026, month: 12, day: 5)
        let schedule = engine.schedule(
            for: date,
            location: .chapelHill,
            method: .isna,
            madhhab: .shafi,
            timeZone: tz
        )

        // Strict chronological progression
        XCTAssertLessThan(schedule.fajr, schedule.sunrise)
        XCTAssertLessThan(schedule.sunrise, schedule.dhuha)
        XCTAssertLessThan(schedule.dhuha, schedule.dhuhr)
        XCTAssertLessThan(schedule.dhuhr, schedule.asr)
        XCTAssertLessThan(schedule.asr, schedule.maghrib)
        XCTAssertLessThan(schedule.maghrib, schedule.isha)
        XCTAssertLessThan(schedule.maghrib, schedule.midnight)
        XCTAssertLessThan(schedule.midnight, schedule.lastThirdOfNight)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz

        // Reference astronomical times for Chapel Hill NC on Dec 5, 2026 (EST):
        // Fajr (15 deg) ~ 5:56 AM, Sunrise ~ 7:11 AM, Dhuhr ~ 12:08 PM, Asr (Shafi) ~ 2:44 PM, Maghrib ~ 5:02 PM, Isha ~ 6:17 PM
        let fajrMins = cal.component(.hour, from: schedule.fajr) * 60 + cal.component(.minute, from: schedule.fajr)
        let sunriseMins = cal.component(.hour, from: schedule.sunrise) * 60 + cal.component(.minute, from: schedule.sunrise)
        let dhuhrMins = cal.component(.hour, from: schedule.dhuhr) * 60 + cal.component(.minute, from: schedule.dhuhr)
        let maghribMins = cal.component(.hour, from: schedule.maghrib) * 60 + cal.component(.minute, from: schedule.maghrib)

        XCTAssertEqual(fajrMins, 5 * 60 + 56, accuracy: 4, "Chapel Hill ISNA Fajr should be ~5:56 AM EST")
        XCTAssertEqual(sunriseMins, 7 * 60 + 11, accuracy: 4, "Chapel Hill Sunrise should be ~7:11 AM EST")
        XCTAssertEqual(dhuhrMins, 12 * 60 + 8, accuracy: 4, "Chapel Hill Dhuhr should be ~12:08 PM EST")
        XCTAssertEqual(maghribMins, 17 * 60 + 2, accuracy: 4, "Chapel Hill Maghrib should be ~5:02 PM EST")
    }

    func testCalculationMethodsDifferCorrectly() {
        let (date, tz) = makeDate(year: 2026, month: 12, day: 5)
        let isna = engine.schedule(for: date, location: .chapelHill, method: .isna, timeZone: tz)
        let mwl = engine.schedule(for: date, location: .chapelHill, method: .mwl, timeZone: tz)
        let egyptian = engine.schedule(for: date, location: .chapelHill, method: .egyptian, timeZone: tz)
        let karachi = engine.schedule(for: date, location: .chapelHill, method: .karachi, timeZone: tz)
        let ummAlQura = engine.schedule(for: date, location: .chapelHill, method: .ummAlQura, timeZone: tz)

        // Deeper Fajr depression angle => earlier Fajr time
        XCTAssertLessThan(egyptian.fajr, mwl.fajr, "Egyptian (19.5°) Fajr must precede MWL (18°)")
        XCTAssertLessThan(mwl.fajr, isna.fajr, "MWL (18°) Fajr must precede ISNA (15°)")
        XCTAssertEqual(mwl.fajr.timeIntervalSince1970, karachi.fajr.timeIntervalSince1970, accuracy: 60)

        // Umm al-Qura Isha = Maghrib + 90 min outside Ramadan
        let ummInterval = ummAlQura.isha.timeIntervalSince(ummAlQura.maghrib)
        XCTAssertEqual(ummInterval, 90 * 60, accuracy: 5, "Umm al-Qura Isha outside Ramadan is +90 min after Maghrib")

        // During Ramadan 1448 AH (Feb 15, 2027), Umm al-Qura Isha extends to +120 min
        let (ramadanDate, rTz) = makeDate(year: 2027, month: 2, day: 15)
        let ummRamadan = engine.schedule(for: ramadanDate, location: .makkah, method: .ummAlQura, timeZone: rTz)
        let ramadanInterval = ummRamadan.isha.timeIntervalSince(ummRamadan.maghrib)
        XCTAssertEqual(ramadanInterval, 120 * 60, accuracy: 5, "Umm al-Qura Isha during Ramadan is +120 min after Maghrib")
    }

    func testHanafiAsrIsLaterThanShafiAsr() {
        let (date, tz) = makeDate(year: 2026, month: 12, day: 5)
        let shafi = engine.schedule(for: date, location: .chapelHill, method: .isna, madhhab: .shafi, timeZone: tz)
        let hanafi = engine.schedule(for: date, location: .chapelHill, method: .isna, madhhab: .hanafi, timeZone: tz)

        let deltaMinutes = hanafi.asr.timeIntervalSince(shafi.asr) / 60.0
        XCTAssertGreaterThan(deltaMinutes, 25, "Hanafi Asr should be noticeably later than Shafi'i Asr")
        XCTAssertLessThan(deltaMinutes, 70)
    }

    func testHighLatitudeSummerSolsticeProducesValidFiniteTimes() {
        let reykjavik = PrayerLocation(latitude: 64.1466, longitude: -21.9426, cityName: "Reykjavik")
        let (summer, tz) = makeDate(year: 2027, month: 6, day: 21, timeZoneID: "Atlantic/Reykjavik")

        for rule in HighLatitudeRule.allCases {
            let schedule = engine.schedule(
                for: summer,
                location: reykjavik,
                method: .mwl,
                highLatitudeRule: rule,
                timeZone: tz
            )
            XCTAssertTrue(schedule.fajr.timeIntervalSince1970.isFinite)
            XCTAssertTrue(schedule.isha.timeIntervalSince1970.isFinite)
            XCTAssertLessThan(schedule.fajr, schedule.sunrise)
            XCTAssertLessThan(schedule.maghrib, schedule.isha)
        }
    }

    func testManualAdjustmentsShiftExactMinutes() {
        let (date, tz) = makeDate(year: 2026, month: 12, day: 5)
        let base = engine.schedule(for: date, location: .charlotte, method: .isna, timeZone: tz)
        let adjusted = engine.schedule(
            for: date,
            location: .charlotte,
            method: .isna,
            adjustments: PrayerAdjustments(fajr: -5, sunrise: 0, dhuhr: 2, asr: 3, maghrib: 4, isha: -2),
            timeZone: tz
        )

        XCTAssertEqual(adjusted.fajr.timeIntervalSince(base.fajr), -5 * 60, accuracy: 0.5)
        XCTAssertEqual(adjusted.dhuhr.timeIntervalSince(base.dhuhr), 2 * 60, accuracy: 0.5)
        XCTAssertEqual(adjusted.maghrib.timeIntervalSince(base.maghrib), 4 * 60, accuracy: 0.5)
        XCTAssertEqual(adjusted.isha.timeIntervalSince(base.isha), -2 * 60, accuracy: 0.5)
    }

    func testQiblaBearingsAndDistances() {
        // Chapel Hill, NC -> Kaaba is ~55.5 deg ENE, ~10,956 km
        let chBearing = PrayerEngine.qiblaBearing(latitude: 35.9132, longitude: -79.0558)
        let chDist = PrayerEngine.distanceToKaabaKm(latitude: 35.9132, longitude: -79.0558)
        XCTAssertEqual(chBearing, 55.5, accuracy: 1.0)
        XCTAssertEqual(chDist, 10_956, accuracy: 60)

        // New York -> ~58.5 deg
        let nyBearing = PrayerEngine.qiblaBearing(latitude: 40.7128, longitude: -74.0060)
        XCTAssertEqual(nyBearing, 58.5, accuracy: 1.0)

        // London -> ~119 deg ESE
        let lonBearing = PrayerEngine.qiblaBearing(latitude: 51.5074, longitude: -0.1278)
        XCTAssertEqual(lonBearing, 119.0, accuracy: 1.0)

        // Tokyo -> ~293 deg WNW
        let tokyoBearing = PrayerEngine.qiblaBearing(latitude: 35.6762, longitude: 139.6503)
        XCTAssertEqual(tokyoBearing, 293.0, accuracy: 1.0)

        // At Kaaba -> distance ~0 km
        let makkahDist = PrayerEngine.distanceToKaabaKm(
            latitude: PrayerEngine.kaabaLatitude,
            longitude: PrayerEngine.kaabaLongitude
        )
        XCTAssertEqual(makkahDist, 0, accuracy: 0.1)
    }

    func testRamadan2027CountdownAndProgress() {
        let (dayOneNoon, tz) = makeDate(year: 2027, month: 2, day: 8, hour: 12)
        let result = engine.nextPrayer(after: dayOneNoon, location: .chapelHill, method: .isna, timeZone: tz)
        let ramadan = engine.ramadanCountdown(at: dayOneNoon, today: result.today, tomorrow: result.tomorrow, timeZone: tz)

        XCTAssertEqual(ramadan.ramadanDayNumber, 1)
        XCTAssertEqual(ramadan.phase, .iftarCountdown)
        let progress = ramadan.progress(at: dayOneNoon)
        XCTAssertGreaterThan(progress, 0.2)
        XCTAssertLessThan(progress, 0.9)
    }
}
