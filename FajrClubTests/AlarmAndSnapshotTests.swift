import XCTest
@testable import FajrClub

final class AlarmAndSnapshotTests: XCTestCase {
    func testFajrAlarmMetadataCodableRoundTrip() throws {
        let metadata = FajrAlarmMetadata(
            kind: .fajr,
            label: "Fajr Alarm",
            mission: .morningDhikr,
            prayerDateISO: "2026-12-05",
            failsafeEnabled: true
        )
        let data = try JSONEncoder().encode(metadata)
        let decoded = try JSONDecoder().decode(FajrAlarmMetadata.self, from: data)
        XCTAssertEqual(decoded, metadata)
    }

    func testSharedScheduleSnapshotCodableRoundTrip() throws {
        let snapshot = SharedScheduleSnapshot.fallback(now: Date(timeIntervalSince1970: 1_796_480_000))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(SharedScheduleSnapshot.self, from: data)
        XCTAssertEqual(decoded.fajrStreak, snapshot.fajrStreak)
        XCTAssertEqual(decoded.schedule.location.cityName, "Chapel Hill, NC")
    }

    func testSharedAlarmStateStoreMissionLifecycle() {
        let day1 = "2099-01-01"
        let day2 = "2099-01-02"
        SharedAlarmStateStore.resetMissionCompletionForTesting()
        XCTAssertFalse(SharedAlarmStateStore.isMissionCompleted(forDateISO: day1))

        // Failsafe retries are date-scoped and reset automatically on the next morning
        XCTAssertEqual(SharedAlarmStateStore.failsafeRetryCount(forDateISO: day1), 0)
        XCTAssertEqual(SharedAlarmStateStore.incrementFailsafeRetryCount(forDateISO: day1), 1)
        XCTAssertEqual(SharedAlarmStateStore.incrementFailsafeRetryCount(forDateISO: day1), 2)
        XCTAssertEqual(SharedAlarmStateStore.incrementFailsafeRetryCount(forDateISO: day1), 3)
        XCTAssertEqual(SharedAlarmStateStore.failsafeRetryCount(forDateISO: day1), 3)
        XCTAssertEqual(SharedAlarmStateStore.failsafeRetryCount(forDateISO: day2), 0)
        XCTAssertEqual(SharedAlarmStateStore.incrementFailsafeRetryCount(forDateISO: day2), 1)

        SharedAlarmStateStore.markMissionCompleted(forDateISO: day2)
        XCTAssertTrue(SharedAlarmStateStore.isMissionCompleted(forDateISO: day2))
        XCTAssertEqual(SharedAlarmStateStore.failsafeRetryCount(forDateISO: day2), 0)
        XCTAssertNil(SharedAlarmStateStore.activeFailsafeAlarmID)

        SharedAlarmStateStore.resetMissionCompletionForTesting()
    }

    func testMathChallengeProblemVerification() {
        let problem = MathChallengeProblem(lhs: 27, rhs: 18)
        XCTAssertEqual(problem.prompt, "27 + 18 = ?")
        XCTAssertEqual(problem.answer, 45)
        XCTAssertEqual(MathChallengeProblem.generateSet(count: 3).count, 3)
    }

    func testStreakCalculatorConsecutiveAndBestStreaks() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let baseDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 8))!

        func iso(_ offset: Int) -> String {
            let d = cal.date(byAdding: .day, value: offset, to: baseDate)!
            return SharedAlarmStateStore.isoDayString(for: d)
        }

        let logs = [
            DailyPrayerLog(dateISO: iso(0), fajrCompleted: true),
            DailyPrayerLog(dateISO: iso(-1), fajrCompleted: true),
            DailyPrayerLog(dateISO: iso(-2), fajrCompleted: true),
            // gap at -3
            DailyPrayerLog(dateISO: iso(-4), fajrCompleted: true),
            DailyPrayerLog(dateISO: iso(-5), fajrCompleted: true),
            DailyPrayerLog(dateISO: iso(-6), fajrCompleted: true),
            DailyPrayerLog(dateISO: iso(-7), fajrCompleted: true)
        ]

        let map = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        XCTAssertEqual(StreakCalculator.currentFajrStreak(logsByISO: map, today: baseDate, calendar: cal), 3)
        XCTAssertEqual(StreakCalculator.longestFajrStreak(logs: logs), 4)
    }
}
