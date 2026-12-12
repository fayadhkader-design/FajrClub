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

    func testFocusShieldProUpgradeReasonExplainsAllAppsMultiAppAndWebDomains() {
        let oneApp = FocusShieldSelectionSummary(applicationCount: 1, categoryCount: 0, webDomainCount: 0)
        XCTAssertNil(oneApp.proUpgradeReason)

        let allCategories = FocusShieldSelectionSummary(applicationCount: 0, categoryCount: 3, webDomainCount: 0)
        XCTAssertTrue(allCategories.proUpgradeReason?.contains("categories or all apps") == true)
        XCTAssertTrue(allCategories.proPaywallHeadline.contains("all apps"))

        let threeApps = FocusShieldSelectionSummary(applicationCount: 3, categoryCount: 0, webDomainCount: 0)
        XCTAssertTrue(threeApps.proUpgradeReason?.contains("3 apps") == true)
        XCTAssertTrue(threeApps.proPaywallHeadline.contains("unlimited"))

        let webOnly = FocusShieldSelectionSummary(applicationCount: 0, categoryCount: 0, webDomainCount: 1)
        XCTAssertTrue(webOnly.proUpgradeReason?.contains("websites") == true)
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
        XCTAssertFalse(decoded.excusedModeEnabled)
        XCTAssertTrue(decoded.pauseAlarmsWhenExcused)
        XCTAssertEqual(decoded.sleepCycleGoal, 5)
        XCTAssertEqual(decoded.preSunriseLastCallMinutes, 15)
        XCTAssertEqual(decoded.preAdhanLeadMinutes, 0)
        XCTAssertFalse(decoded.silentPrayerBanners)
    }

    func testBarcodeMissionAndCustomTonesMetadata() {
        XCTAssertTrue(WakeMissionType.barcodeScan.isPro)
        XCTAssertFalse(WakeMissionType.tapAwake.isPro)
        XCTAssertFalse(WakeMissionType.none.isPro)
        XCTAssertNil(AlarmTone.systemDefault.bundledResourceName)
        XCTAssertEqual(AlarmTone.dawnHorizon.bundledResourceName, "dawn_horizon.caf")
        XCTAssertEqual(AlarmTone.fajrBell.bundledResourceName, "fajr_bell.caf")
    }

    func testStreakCalculatorBridgesExcusedDaysWithoutBreakingOrIncrementing() {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.date(from: DateComponents(year: 2027, month: 2, day: 20, hour: 9))!

        func dayISO(_ offset: Int) -> String {
            let d = cal.date(byAdding: .day, value: offset, to: today)!
            return SharedAlarmStateStore.isoDayString(for: d)
        }

        // Logged today & yesterday, EXCUSED for 4 consecutive days (-2..-5), logged -6 & -7
        let logList = [
            DailyPrayerLog(dateISO: dayISO(0), fajrCompleted: true),
            DailyPrayerLog(dateISO: dayISO(-1), fajrCompleted: true),
            DailyPrayerLog(dateISO: dayISO(-2), isExcused: true),
            DailyPrayerLog(dateISO: dayISO(-3), isExcused: true),
            DailyPrayerLog(dateISO: dayISO(-4), isExcused: true),
            DailyPrayerLog(dateISO: dayISO(-5), isExcused: true),
            DailyPrayerLog(dateISO: dayISO(-6), fajrCompleted: true),
            DailyPrayerLog(dateISO: dayISO(-7), fajrCompleted: true)
        ]
        let map = Dictionary(uniqueKeysWithValues: logList.map { ($0.dateISO, $0) })

        // Free mode (no weekly freeze): excused days still bridge cleanly -> 4 completed days
        XCTAssertEqual(
            StreakCalculator.currentFajrStreak(logsByISO: map, today: today, calendar: cal, allowWeeklyFreeze: false),
            4
        )
        XCTAssertEqual(StreakCalculator.longestFajrStreak(logs: logList), 4)
    }

    func testFajrBedtimeCalculatorSleepCycleMath() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let fajr5AM = cal.date(from: DateComponents(year: 2027, month: 2, day: 10, hour: 5, minute: 0))!

        // 5 cycles (450 min) + 15 min buffer = 465 min before 5:00 AM = 9:15 PM previous evening
        let fiveCycles = FajrBedtimeCalculator.bedtime(forFajrAlarm: fajr5AM, cycles: 5, windDownBufferMinutes: 15)
        let comps = cal.dateComponents([.day, .hour, .minute], from: fiveCycles)
        XCTAssertEqual(comps.day, 9)
        XCTAssertEqual(comps.hour, 21)
        XCTAssertEqual(comps.minute, 15)

        let options = FajrBedtimeCalculator.options(forFajrAlarm: fajr5AM)
        XCTAssertEqual(options.map(\.cycles), [6, 5, 4])
    }

    func testIslamicCalendarHelperHijriFridayAndSunnahFasts() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!

        // Friday, Dec 11, 2026
        let friday = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 12))!
        XCTAssertTrue(IslamicCalendarHelper.isFriday(friday, timeZone: cal.timeZone))

        // Monday, Dec 7, 2026 -> Sunnah Fast
        let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12))!
        XCTAssertFalse(IslamicCalendarHelper.isFriday(monday, timeZone: cal.timeZone))
        XCTAssertNotNil(IslamicCalendarHelper.sunnahFastReason(for: monday, timeZone: cal.timeZone))

        // Hijri offset shifts formatted date cleanly
        let d0 = IslamicCalendarHelper.hijriDateString(for: monday, dayOffset: 0, timeZone: cal.timeZone)
        let d1 = IslamicCalendarHelper.hijriDateString(for: monday, dayOffset: 1, timeZone: cal.timeZone)
        XCTAssertNotEqual(d0, d1)
    }

    func testFocusShieldConfigBackwardsCompatibleDecode() throws {
        let legacyJSON = """
        {
            "bedtimeShieldEnabled": true,
            "bedtimeHour": 22,
            "bedtimeMinute": 30,
            "salahWindowEnabled": false,
            "salahWindowMinutes": 15,
            "shieldedPrayers": ["fajr"],
            "strictPartnerUnlockEnabled": false,
            "partnerPairingSeed": "ABC234"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(FocusShieldConfig.self, from: legacyJSON)
        XCTAssertTrue(decoded.bedtimeShieldEnabled)
        XCTAssertEqual(decoded.bedtimeHour, 22)
        XCTAssertFalse(decoded.syncBedtimeToFajr)
        XCTAssertEqual(decoded.sleepCycleTarget, 5)
        XCTAssertTrue(decoded.dhikrUnlockEnabled)
    }

    func testRegionalCalculationMethodRecommendation() {
        // Chapel Hill, NC -> ISNA
        XCTAssertEqual(CalculationMethod.recommended(forLatitude: 35.9132, longitude: -79.0558), .isna)
        // Makkah -> Umm al-Qura
        XCTAssertEqual(CalculationMethod.recommended(forLatitude: 21.4225, longitude: 39.8262), .ummAlQura)
        // Karachi -> Karachi
        XCTAssertEqual(CalculationMethod.recommended(forLatitude: 24.8607, longitude: 67.0011), .karachi)
        // Cairo -> Egyptian
        XCTAssertEqual(CalculationMethod.recommended(forLatitude: 30.0444, longitude: 31.2357), .egyptian)
        // London -> MWL
        XCTAssertEqual(CalculationMethod.recommended(forLatitude: 51.5074, longitude: -0.1278), .mwl)
    }

    func testOnboardingProfileOptimizerTailorsPreferences() {
        let makkah = PrayerLocation(latitude: 21.4225, longitude: 39.8262, cityName: "Makkah")

        // Deep sleeper + late scrolling (Free)
        var deepFree = UserPreferences()
        deepFree.applyOnboardingProfile(sleeper: .deep, obstacle: .lateScrolling, location: makkah, isPro: false)
        XCTAssertEqual(deepFree.calculationMethod, .ummAlQura)
        XCTAssertEqual(deepFree.alarmTone, .fajrBell)
        XCTAssertEqual(deepFree.fajrAlarmOffsetMinutes, -10)
        XCTAssertEqual(deepFree.preSunriseLastCallMinutes, 20)
        XCTAssertEqual(deepFree.wakeMission, .tapAwake)
        XCTAssertFalse(deepFree.failsafeReRingEnabled)
        XCTAssertTrue(deepFree.bedtimeWindDownReminderEnabled)

        // Deep sleeper + late scrolling (Pro)
        var deepPro = UserPreferences()
        deepPro.applyOnboardingProfile(sleeper: .deep, obstacle: .lateScrolling, location: makkah, isPro: true)
        XCTAssertEqual(deepPro.wakeMission, .wuduCheckIn)
        XCTAssertTrue(deepPro.failsafeReRingEnabled)

        // Light sleeper + manual calculation method preserved
        var manual = UserPreferences(calculationMethod: .moonsighting)
        manual.applyOnboardingProfile(
            sleeper: .light,
            obstacle: .silentMode,
            location: makkah,
            didManuallyChooseMethod: true,
            isPro: false
        )
        XCTAssertEqual(manual.calculationMethod, .moonsighting)
        XCTAssertEqual(manual.alarmTone, .dawnHorizon)
        XCTAssertEqual(manual.fajrAlarmOffsetMinutes, 0)
        XCTAssertEqual(manual.preSunriseLastCallMinutes, 15)
        XCTAssertFalse(manual.bedtimeWindDownReminderEnabled)
    }

    func testShieldReasonAssociatedPrayerMapping() {
        XCTAssertEqual(ShieldReason.fajrWindow.associatedPrayer, .fajr)
        XCTAssertEqual(ShieldReason.dhuhrWindow.associatedPrayer, .dhuhr)
        XCTAssertEqual(ShieldReason.asrWindow.associatedPrayer, .asr)
        XCTAssertEqual(ShieldReason.maghribWindow.associatedPrayer, .maghrib)
        XCTAssertEqual(ShieldReason.ishaWindow.associatedPrayer, .isha)
        XCTAssertNil(ShieldReason.bedtimePreFajr.associatedPrayer)
        XCTAssertNil(ShieldReason.manualFocus.associatedPrayer)
    }

    func testTrialDayFiveReminderSchedulesFiveDaysOut() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 10, minute: 0))!
        let reminder = PrayerNotificationService.trialDayFiveReminderDate(from: start, calendar: cal)
        let diff = cal.dateComponents([.day], from: start, to: reminder).day
        XCTAssertEqual(diff, 5)
    }

    func testStoreReviewPromptPolicyMilestonesAndCooldown() {
        let base = Date(timeIntervalSince1970: 1_760_000_000)

        // Eligible triggers
        XCTAssertTrue(StoreReviewPromptPolicy.shouldPrompt(trigger: .wakeMissionCompleted, currentVersion: "1.0.1", lastPromptDate: nil, lastPromptVersion: nil, now: base))
        XCTAssertTrue(StoreReviewPromptPolicy.shouldPrompt(trigger: .fajrStreakMilestone(3), currentVersion: "1.0.1", lastPromptDate: nil, lastPromptVersion: nil, now: base))
        XCTAssertFalse(StoreReviewPromptPolicy.shouldPrompt(trigger: .fajrStreakMilestone(2), currentVersion: "1.0.1", lastPromptDate: nil, lastPromptVersion: nil, now: base))

        // Blocked on same version
        XCTAssertFalse(StoreReviewPromptPolicy.shouldPrompt(trigger: .fajrStreakMilestone(7), currentVersion: "1.0.1", lastPromptDate: base, lastPromptVersion: "1.0.1", now: base.addingTimeInterval(100 * 86_400)))

        // Blocked inside 90-day cooldown even on newer version
        XCTAssertFalse(StoreReviewPromptPolicy.shouldPrompt(trigger: .fajrStreakMilestone(7), currentVersion: "1.1.0", lastPromptDate: base, lastPromptVersion: "1.0.1", now: base.addingTimeInterval(45 * 86_400)))

        // Allowed on newer version after 90-day cooldown
        XCTAssertTrue(StoreReviewPromptPolicy.shouldPrompt(trigger: .fajrStreakMilestone(7), currentVersion: "1.1.0", lastPromptDate: base, lastPromptVersion: "1.0.1", now: base.addingTimeInterval(95 * 86_400)))
    }

    func testFajrAdhanToneMetadataAndBundledCAFExists() {
        XCTAssertEqual(AlarmTone.fajrAdhan.displayName, "Adhan")
        XCTAssertEqual(AlarmTone.fajrAdhan.bundledResourceName, "fajr_adhan.caf")
        XCTAssertNotNil(Bundle.main.url(forResource: "fajr_adhan", withExtension: "caf"))
    }
}
