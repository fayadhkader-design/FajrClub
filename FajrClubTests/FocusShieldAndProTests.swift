import DeviceActivity
import Foundation
import XCTest
@testable import FajrClub

final class FocusShieldAndProTests: XCTestCase {
    func testAccountabilityCodeGeneratorDeterministicAndWindowTolerance() {
        let seed = "UNC27F"
        let baseDate = Date(timeIntervalSince1970: 1_800_000_000) // aligned to 10-min boundary
        let codeNow = AccountabilityCodeGenerator.code(forSeed: seed, at: baseDate)
        XCTAssertEqual(codeNow.count, 4)
        XCTAssertTrue(codeNow.allSatisfy(\.isNumber))

        // Same window produces identical 4-digit code
        let withinWindow = baseDate.addingTimeInterval(240)
        XCTAssertEqual(AccountabilityCodeGenerator.code(forSeed: seed, at: withinWindow), codeNow)
        XCTAssertTrue(AccountabilityCodeGenerator.verify(input: codeNow, seed: " unc27f ", at: withinWindow))

        // Previous window still accepted immediately after rotation boundary
        let nextWindow = baseDate.addingTimeInterval(AccountabilityCodeGenerator.windowSeconds + 15)
        XCTAssertTrue(AccountabilityCodeGenerator.verify(input: codeNow, seed: seed, at: nextWindow))

        // Two windows later is rejected
        let staleWindow = baseDate.addingTimeInterval(AccountabilityCodeGenerator.windowSeconds * 2 + 15)
        XCTAssertFalse(AccountabilityCodeGenerator.verify(input: codeNow, seed: seed, at: staleWindow))

        // Wrong code is rejected
        let wrong = codeNow == "0000" ? "9999" : "0000"
        XCTAssertFalse(AccountabilityCodeGenerator.verify(input: wrong, seed: seed, at: baseDate))
    }

    func testFocusShieldFreeVsProLimits() {
        let empty = FocusShieldSelectionSummary(applicationCount: 0, categoryCount: 0, webDomainCount: 0)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertFalse(empty.exceedsFreeLimit)

        let oneApp = FocusShieldSelectionSummary(applicationCount: 1, categoryCount: 0, webDomainCount: 0)
        XCTAssertFalse(oneApp.exceedsFreeLimit)

        let twoApps = FocusShieldSelectionSummary(applicationCount: 2, categoryCount: 0, webDomainCount: 0)
        XCTAssertTrue(twoApps.exceedsFreeLimit)

        let oneCategory = FocusShieldSelectionSummary(applicationCount: 0, categoryCount: 1, webDomainCount: 0)
        XCTAssertTrue(oneCategory.exceedsFreeLimit)

        let oneWebDomain = FocusShieldSelectionSummary(applicationCount: 0, categoryCount: 0, webDomainCount: 1)
        XCTAssertTrue(oneWebDomain.exceedsFreeLimit)
    }

    func testEmergencyOverrideLimitOncePerDay() {
        var config = FocusShieldConfig()
        XCTAssertTrue(config.canUseEmergencyOverride(todayISO: "2027-02-08"))

        config.lastEmergencyOverrideDateISO = "2027-02-08"
        XCTAssertFalse(config.canUseEmergencyOverride(todayISO: "2027-02-08"))
        XCTAssertTrue(config.canUseEmergencyOverride(todayISO: "2027-02-09"))
    }

    func testDeviceActivityNameMapsToExpectedShieldReasons() {
        XCTAssertEqual(DeviceActivityName.bedtimePreFajr.shieldReason, .bedtimePreFajr)
        XCTAssertEqual(DeviceActivityName.salahWindow(for: .fajr).shieldReason, .fajrWindow)
        XCTAssertEqual(DeviceActivityName.salahWindow(for: .dhuhr).shieldReason, .dhuhrWindow)
        XCTAssertEqual(DeviceActivityName.salahWindow(for: .asr).shieldReason, .asrWindow)
        XCTAssertEqual(DeviceActivityName.salahWindow(for: .maghrib).shieldReason, .maghribWindow)
        XCTAssertEqual(DeviceActivityName.salahWindow(for: .isha).shieldReason, .ishaWindow)
    }

    func testStreakCalculatorWeeklyFreezeProtectsSingleGapForProOnly() {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.date(from: DateComponents(year: 2027, month: 2, day: 15, hour: 9))!

        func dayISO(_ offset: Int) -> String {
            let d = cal.date(byAdding: .day, value: offset, to: today)!
            return SharedAlarmStateStore.isoDayString(for: d)
        }

        // Logged today, yesterday, MISSED -2 days ago, logged -3 and -4 days ago
        let logs: [String: DailyPrayerLog] = [
            dayISO(0): DailyPrayerLog(dateISO: dayISO(0), fajrCompleted: true),
            dayISO(-1): DailyPrayerLog(dateISO: dayISO(-1), fajrCompleted: true),
            dayISO(-3): DailyPrayerLog(dateISO: dayISO(-3), fajrCompleted: true),
            dayISO(-4): DailyPrayerLog(dateISO: dayISO(-4), fajrCompleted: true)
        ]

        // Without Weekly Freeze (Free): streak stops at 2
        XCTAssertEqual(
            StreakCalculator.currentFajrStreak(logsByISO: logs, today: today, calendar: cal, allowWeeklyFreeze: false),
            2
        )

        // With Weekly Freeze (Pro): single gap is bridged -> streak = 4 logged days
        XCTAssertEqual(
            StreakCalculator.currentFajrStreak(logsByISO: logs, today: today, calendar: cal, allowWeeklyFreeze: true),
            4
        )
    }

    func testUserPreferencesBackwardsCompatibleDecodeFromBuild1Payload() throws {
        // Legacy Build 1 JSON missing tahajjud, extraPrayerAlarms, prayerReminderNotifications, alarmTone, barcode, streakFreeze
        let legacyJSON = """
        {
            "hasCompletedOnboarding": true,
            "displayName": "Fayadh",
            "wakeGoalDescription": "Wake up on Silent Mode every Fajr",
            "calculationMethod": "isna",
            "asrMadhhab": "shafi",
            "highLatitudeRule": "middleOfTheNight",
            "adjustments": {"fajr": 0, "sunrise": 0, "dhuhr": 0, "asr": 0, "maghrib": 0, "isha": 0},
            "fajrAlarmEnabled": true,
            "fajrAlarmOffsetMinutes": -10,
            "suhoorAlarmEnabled": false,
            "suhoorOffsetMinutesBeforeFajr": 45,
            "wakeMission": "morningDhikr",
            "failsafeReRingEnabled": true,
            "ramadanModeEnabled": true
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(UserPreferences.self, from: legacyJSON)
        XCTAssertTrue(decoded.hasCompletedOnboarding)
        XCTAssertEqual(decoded.displayName, "Fayadh")
        XCTAssertEqual(decoded.fajrAlarmOffsetMinutes, -10)
        XCTAssertEqual(decoded.alarmTone, .dawnHorizon)
        XCTAssertFalse(decoded.tahajjudAlarmEnabled)
        XCTAssertTrue(decoded.extraPrayerAlarms.isEmpty)
        XCTAssertEqual(decoded.prayerReminderNotifications, Set(Prayer.allCases))
        XCTAssertTrue(decoded.streakFreezeEnabled)
    }

    func testBarcodeMissionAndCustomTonesMetadata() {
        XCTAssertTrue(WakeMissionType.barcodeScan.isPro)
        XCTAssertFalse(WakeMissionType.tapAwake.isPro)
        XCTAssertNil(AlarmTone.systemDefault.bundledResourceName)
        XCTAssertEqual(AlarmTone.dawnHorizon.bundledResourceName, "dawn_horizon.caf")
        XCTAssertEqual(AlarmTone.fajrBell.bundledResourceName, "fajr_bell.caf")
    }
}
