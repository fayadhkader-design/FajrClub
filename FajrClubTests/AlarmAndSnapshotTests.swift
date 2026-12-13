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

    func testWidgetSnapshotRefreshedRollsOverStaleYesterdaySnapshot() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let yesterdayNoon = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
        let todayMidMorning = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 9))!

        let staleSnapshot = SharedScheduleSnapshot.fallback(now: yesterdayNoon)
        let refreshed = staleSnapshot.refreshed(for: todayMidMorning, calendar: cal)
        let next = refreshed.nextPrayerEntry(after: todayMidMorning)

        XCTAssertTrue(next.time > todayMidMorning, "Widget next prayer must always be in the future, never counting up")
        XCTAssertEqual(next.prayer, .dhuhr)
        XCTAssertTrue(refreshed.completedPrayersToday.isEmpty)
        XCTAssertEqual(refreshed.fajrStreak, staleSnapshot.fajrStreak)
    }

    func testSharedAlarmStateStorePersistsSelectedAlarmTone() {
        let original = SharedAlarmStateStore.selectedAlarmTone
        SharedAlarmStateStore.selectedAlarmTone = .fajrBell
        XCTAssertEqual(SharedAlarmStateStore.selectedAlarmTone, .fajrBell)
        SharedAlarmStateStore.selectedAlarmTone = .systemDefault
        XCTAssertEqual(SharedAlarmStateStore.selectedAlarmTone, .systemDefault)
        SharedAlarmStateStore.selectedAlarmTone = original
    }

    @MainActor
    func testPostMidnightTahajjudFindsUpcomingEarlyMorningLastThird() async {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let halfPastMidnight = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 0, minute: 30))!

        let engine = PrayerEngine()
        let service = FajrAlarmService(observeSystemUpdates: false)
        var prefs = UserPreferences()
        prefs.fajrAlarmEnabled = true
        prefs.tahajjudAlarmEnabled = true

        await service.syncRollingSchedule(
            engine: engine,
            location: .chapelHill,
            preferences: prefs,
            isPro: true,
            now: halfPastMidnight
        )

        guard let nextTahajjud = service.nextArmedTahajjudTime else {
            XCTFail("Expected nextArmedTahajjudTime to be computed after midnight")
            return
        }
        // Must arm THIS morning's (~2:30-4:00 AM Dec 7) Tahajjud, not skip ahead 24h to Dec 8!
        let hoursAhead = nextTahajjud.timeIntervalSince(halfPastMidnight) / 3600.0
        XCTAssertGreaterThan(hoursAhead, 0.5)
        XCTAssertLessThan(hoursAhead, 6.0)
    }

    func testFailsafeWindowBlocksMiddayOrWrongDayReRings() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let fajrMorning = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 6, minute: 0))!
        let validUntil = fajrMorning.addingTimeInterval(75 * 60).timeIntervalSince1970 // 7:15 AM
        let dayISO = SharedAlarmStateStore.isoDayString(for: fajrMorning)

        // 6:05 AM on Fajr day -> allowed
        let at605AM = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 6, minute: 5))!
        XCTAssertTrue(
            AlarmStoppedFailsafeIntent.isWithinFailsafeWindow(
                now: at605AM,
                validUntilEpoch: validUntil,
                prayerDateISO: dayISO
            )
        )

        // 12:08 PM (Dhuhr) -> strictly blocked!
        let atNoon = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 12, minute: 8))!
        XCTAssertFalse(
            AlarmStoppedFailsafeIntent.isWithinFailsafeWindow(
                now: atNoon,
                validUntilEpoch: validUntil,
                prayerDateISO: dayISO
            )
        )

        // Next day morning -> strictly blocked!
        let nextDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 6, minute: 5))!
        XCTAssertFalse(
            AlarmStoppedFailsafeIntent.isWithinFailsafeWindow(
                now: nextDay,
                validUntilEpoch: validUntil,
                prayerDateISO: dayISO
            )
        )

        // Missing/zero expiration -> strictly blocked!
        XCTAssertFalse(
            AlarmStoppedFailsafeIntent.isWithinFailsafeWindow(
                now: at605AM,
                validUntilEpoch: 0,
                prayerDateISO: dayISO
            )
        )
    }

    func testPendingMissionTriggerExpiresBeforeMidday() {
        SharedAlarmStateStore.pendingMissionTrigger = true
        let triggeredAt = SharedAlarmStateStore.pendingMissionTriggeredAt ?? .now

        // 10 minutes after trigger -> fresh
        XCTAssertTrue(
            SharedAlarmStateStore.hasFreshPendingMissionTrigger(
                now: triggeredAt.addingTimeInterval(10 * 60)
            )
        )

        // 6 hours later (e.g. 6 AM -> 12 PM Dhuhr tap) -> expired
        XCTAssertFalse(
            SharedAlarmStateStore.hasFreshPendingMissionTrigger(
                now: triggeredAt.addingTimeInterval(6 * 3600)
            )
        )

        SharedAlarmStateStore.pendingMissionTrigger = false
        XCTAssertFalse(SharedAlarmStateStore.hasFreshPendingMissionTrigger())
    }

    func testOnlyFajrRelatedAlarmsAttachWakeMission() {
        XCTAssertTrue(FajrAlarmMetadata.Kind.fajr.usesWakeMission)
        XCTAssertTrue(FajrAlarmMetadata.Kind.failsafeReRing.usesWakeMission)
        XCTAssertTrue(FajrAlarmMetadata.Kind.testFiveSecond.usesWakeMission)
        XCTAssertFalse(FajrAlarmMetadata.Kind.dailyPrayer.usesWakeMission)
        XCTAssertFalse(FajrAlarmMetadata.Kind.suhoor.usesWakeMission)
        XCTAssertFalse(FajrAlarmMetadata.Kind.tahajjud.usesWakeMission)
    }

    @MainActor
    func testNotificationBridgeBuffersColdLaunchAndDeliversFromBackgroundThread() async {
        let bridge = NotificationCenterDelegateBridge.shared
        bridge.resetForTesting()

        // 1. Cold launch: notification arrives on a background XPC queue before AppState attaches
        let coldURL = AppConstants.DeepLink.shieldUnlockURL
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                bridge.handleIncomingDeepLink(coldURL)
                continuation.resume()
            }
        }

        var received: [URL] = []
        let coldDelivered = expectation(description: "Cold-launch notification replayed on main actor")
        bridge.setDeepLinkHandler { url in
            XCTAssertTrue(Thread.isMainThread)
            received.append(url)
            coldDelivered.fulfill()
        }
        await fulfillment(of: [coldDelivered], timeout: 2.0)
        XCTAssertEqual(received, [coldURL], "Cold-launch notification deep link must replay when handler attaches")

        // 2. Warm launch: Asr notification tapped on background queue delivers on main actor cleanly
        let warmURL = AppConstants.DeepLink.todayTabURL
        let warmDelivered = expectation(description: "Warm notification delivered on main thread")
        bridge.setDeepLinkHandler { url in
            XCTAssertTrue(Thread.isMainThread)
            received.append(url)
            warmDelivered.fulfill()
        }

        DispatchQueue.global(qos: .userInitiated).async {
            bridge.handleIncomingDeepLink(warmURL)
        }

        await fulfillment(of: [warmDelivered], timeout: 2.0)
        XCTAssertEqual(received, [coldURL, warmURL])
        bridge.resetForTesting()
    }

    func testStreakCalculatorRecentSevenDaysOrderAndStates() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 10))!

        func dayISO(_ offset: Int) -> String {
            let d = cal.date(byAdding: .day, value: offset, to: today)!
            return SharedAlarmStateStore.isoDayString(for: d)
        }

        let logs: [String: DailyPrayerLog] = [
            dayISO(0): DailyPrayerLog(dateISO: dayISO(0), fajrCompleted: true),
            dayISO(-1): DailyPrayerLog(dateISO: dayISO(-1), isExcused: true),
            dayISO(-2): DailyPrayerLog(dateISO: dayISO(-2), fajrCompleted: true)
        ]

        let seven = StreakCalculator.recentSevenDays(logsByISO: logs, today: today, calendar: cal)
        XCTAssertEqual(seven.count, 7)
        XCTAssertEqual(seven.last?.id, dayISO(0))
        XCTAssertTrue(seven.last?.isToday == true)
        XCTAssertTrue(seven.last?.isCompleted == true)
        XCTAssertTrue(seven[5].isExcused)
        XCTAssertFalse(seven[5].isToday)
        XCTAssertTrue(seven[4].isCompleted)
        XCTAssertFalse(seven[0].isCompleted)
    }

    func testBackgroundRefreshCoordinatorRunsSafelyFromBackgroundQueue() async {
        let mockTask = MockBackgroundRefreshTask()
        let completed = expectation(description: "Background refresh completes once on background dispatch")
        mockTask.onComplete = { _ in
            completed.fulfill()
        }

        // Simulate iOS invoking BGTaskScheduler's launchHandler on a non-main GCD queue.
        DispatchQueue.global(qos: .background).async {
            BackgroundRefreshCoordinator.shared.handleBackgroundRefresh(
                mockTask,
                scheduleNext: false
            ) {
                await Task.yield()
                return true
            }
        }

        await fulfillment(of: [completed], timeout: 3.0)
        XCTAssertEqual(mockTask.completionHistory, [true])
    }

    func testBackgroundRefreshExpirationHandlerRunsFromBackgroundQueueAndCompletesOnce() async {
        let mockTask = MockBackgroundRefreshTask()
        let started = expectation(description: "Background work started")
        let expired = expectation(description: "Task completed once with false on expiration")
        mockTask.onComplete = { _ in
            expired.fulfill()
        }

        DispatchQueue.global(qos: .background).async {
            BackgroundRefreshCoordinator.shared.handleBackgroundRefresh(
                mockTask,
                scheduleNext: false
            ) {
                started.fulfill()
                try? await Task.sleep(for: .seconds(5))
                return !Task.isCancelled
            }
        }

        await fulfillment(of: [started], timeout: 3.0)

        // Simulate iOS firing expirationHandler from another background queue.
        DispatchQueue.global(qos: .utility).async {
            mockTask.expirationHandler?()
        }

        await fulfillment(of: [expired], timeout: 3.0)
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(
            mockTask.completionHistory,
            [false],
            "Expiration must cancel work and call setTaskCompleted(success: false) strictly once"
        )
    }

    func testBackgroundTaskCompletionGateIsOneShotAcrossConcurrentThreads() {
        let collector = LockedBoolCollector()
        let gate = BackgroundTaskCompletionGate { success in
            collector.append(success)
        }

        let group = DispatchGroup()
        for i in 0..<16 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                gate.completeOnce(success: i.isMultiple(of: 2))
                group.leave()
            }
        }

        XCTAssertEqual(group.wait(timeout: .now() + 3.0), .success)
        XCTAssertEqual(collector.values.count, 1, "Completion gate must invoke setTaskCompleted at most once")
    }
}

private final class LockedBoolCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Bool] = []

    func append(_ value: Bool) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }

    var values: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private final class MockBackgroundRefreshTask: BackgroundRefreshTaskProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var _expirationHandler: (() -> Void)?
    private var _completionHistory: [Bool] = []
    var onComplete: (@Sendable (Bool) -> Void)?

    var expirationHandler: (() -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _expirationHandler
        }
        set {
            lock.lock()
            _expirationHandler = newValue
            lock.unlock()
        }
    }

    var completionHistory: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return _completionHistory
    }

    func setTaskCompleted(success: Bool) {
        lock.lock()
        _completionHistory.append(success)
        let callback = onComplete
        lock.unlock()
        callback?(success)
    }
}
