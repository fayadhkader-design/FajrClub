import AlarmKit
import Foundation
import Observation
import SwiftUI

/// Non-isolated bridge isolating non-Sendable AlarmManager / AlarmConfiguration calls
/// cleanly from @MainActor UI state under Swift 6 strict concurrency.
private enum AlarmKitBridge {
    static func requestAuthorization() async throws -> AlarmManager.AuthorizationState {
        try await AlarmManager.shared.requestAuthorization()
    }

    static func scheduleFixedAlarm(
        id: UUID,
        fireDate: Date,
        kind: FajrAlarmMetadata.Kind,
        title: String,
        label: String,
        mission: WakeMissionType,
        dayISO: String,
        failsafeEnabled: Bool
    ) async throws -> Alarm {
        let presentation = makePresentation(
            title: LocalizedStringResource(stringLiteral: title),
            countdownTitle: nil,
            mission: mission
        )
        let metadata = FajrAlarmMetadata(
            kind: kind,
            label: label,
            mission: mission,
            prayerDateISO: dayISO,
            failsafeEnabled: failsafeEnabled
        )
        let attributes = AlarmAttributes<FajrAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: FajrTheme.horizonGold
        )
        let configuration = AlarmManager.AlarmConfiguration<FajrAlarmMetadata>.alarm(
            schedule: .fixed(fireDate),
            attributes: attributes,
            stopIntent: AlarmStoppedFailsafeIntent(
                prayerDateISO: dayISO,
                mission: mission,
                failsafeEnabled: failsafeEnabled
            ),
            secondaryIntent: StartWakeMissionIntent(
                alarmID: id.uuidString,
                mission: mission
            ),
            sound: .default
        )
        return try await AlarmManager.shared.schedule(id: id, configuration: configuration)
    }

    static func scheduleTimerAlarm(
        id: UUID,
        duration: TimeInterval,
        kind: FajrAlarmMetadata.Kind,
        title: String,
        countdownTitle: String,
        label: String,
        mission: WakeMissionType,
        dayISO: String,
        failsafeEnabled: Bool
    ) async throws -> Alarm {
        let presentation = makePresentation(
            title: LocalizedStringResource(stringLiteral: title),
            countdownTitle: LocalizedStringResource(stringLiteral: countdownTitle),
            mission: mission
        )
        let metadata = FajrAlarmMetadata(
            kind: kind,
            label: label,
            mission: mission,
            prayerDateISO: dayISO,
            failsafeEnabled: failsafeEnabled
        )
        let attributes = AlarmAttributes<FajrAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: FajrTheme.horizonGold
        )
        let configuration = AlarmManager.AlarmConfiguration<FajrAlarmMetadata>.timer(
            duration: duration,
            attributes: attributes,
            stopIntent: AlarmStoppedFailsafeIntent(
                prayerDateISO: dayISO,
                mission: mission,
                failsafeEnabled: failsafeEnabled
            ),
            secondaryIntent: StartWakeMissionIntent(
                alarmID: id.uuidString,
                mission: mission
            ),
            sound: .default
        )
        return try await AlarmManager.shared.schedule(id: id, configuration: configuration)
    }

    private static func makePresentation(
        title: LocalizedStringResource,
        countdownTitle: LocalizedStringResource?,
        mission: WakeMissionType
    ) -> AlarmPresentation {
        let wakeButton = AlarmButton(
            text: "Wake Mission",
            textColor: FajrTheme.obsidian,
            systemImageName: mission.sfSymbol
        )

        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(
                title: title,
                secondaryButton: wakeButton,
                secondaryButtonBehavior: .custom
            )
        } else {
            let legacyStop = AlarmButton(
                text: "Stop",
                textColor: .white,
                systemImageName: "xmark.circle.fill"
            )
            alert = AlarmPresentation.Alert(
                title: title,
                stopButton: legacyStop,
                secondaryButton: wakeButton,
                secondaryButtonBehavior: .custom
            )
        }

        let countdown = countdownTitle.map { AlarmPresentation.Countdown(title: $0) }
        return AlarmPresentation(alert: alert, countdown: countdown)
    }
}

/// Native iOS 26 AlarmKit scheduler for Silent-Mode Fajr & Suhoor wake-ups,
/// custom Wake Mission AppIntent triggers, 30-second re-ring failsafes, and 5-second test mode.
@MainActor
@Observable
public final class FajrAlarmService {
    public private(set) var authorizationState: AlarmManager.AuthorizationState = .notDetermined
    public private(set) var scheduledAlarms: [Alarm] = []
    public private(set) var nextArmedFajrTime: Date?
    public private(set) var nextArmedSuhoorTime: Date?
    public private(set) var lastSyncDescription: String = "Not armed yet"
    public private(set) var lastErrorMessage: String?
    public private(set) var testAlarmCountdownRemaining: Int?
    public private(set) var isScheduling: Bool = false

    private let trackedIDsKey = "fajrclub.alarm.trackedScheduledIDs"
    private var activeTestAlarmID: UUID?
    private let taskBag = CancellableTaskBag()
    private var testCountdownTask: Task<Void, Never>?

    public init(observeSystemUpdates: Bool = true) {
        authorizationState = AlarmManager.shared.authorizationState
        refreshExistingAlarms()
        if observeSystemUpdates {
            startObserving()
        }
    }

    public var isAuthorized: Bool {
        authorizationState == .authorized
    }

    public func requestAuthorization() async -> Bool {
        lastErrorMessage = nil
        do {
            let state = try await AlarmKitBridge.requestAuthorization()
            authorizationState = state
            refreshExistingAlarms()
            return state == .authorized
        } catch {
            lastErrorMessage = "Alarm permission unavailable: \(error.localizedDescription)"
            return false
        }
    }

    public func refreshExistingAlarms() {
        authorizationState = AlarmManager.shared.authorizationState
        if let existing = try? AlarmManager.shared.alarms {
            scheduledAlarms = existing
        }
    }

    /// Cancels prior FajrClub rolling alarms and schedules a fresh 7-day queue
    /// of exact Fajr (and optional Suhoor) dates computed on-device.
    public func syncRollingSchedule(
        engine: PrayerEngine,
        location: PrayerLocation,
        preferences: UserPreferences,
        now: Date = .now
    ) async {
        SharedAlarmStateStore.isFailsafeEnabled = preferences.failsafeReRingEnabled
        lastErrorMessage = nil

        guard preferences.fajrAlarmEnabled || preferences.suhoorAlarmEnabled else {
            cancelTrackedAlarms()
            nextArmedFajrTime = nil
            nextArmedSuhoorTime = nil
            lastSyncDescription = "Silent-Mode Fajr alarm paused"
            return
        }

        // Always compute preview target times for UI even before system authorization
        let upcomingDays = (0..<7).compactMap { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: now)
        }

        var fajrTargets: [(Date, String)] = []
        var suhoorTargets: [(Date, String)] = []

        for day in upcomingDays {
            let schedule = engine.schedule(
                for: day,
                location: location,
                method: preferences.calculationMethod,
                madhhab: preferences.asrMadhhab,
                highLatitudeRule: preferences.highLatitudeRule,
                adjustments: preferences.adjustments
            )
            let dayISO = SharedAlarmStateStore.isoDayString(for: day)

            if preferences.fajrAlarmEnabled {
                let fireDate = schedule.fajr.addingTimeInterval(Double(preferences.fajrAlarmOffsetMinutes) * 60)
                if fireDate > now.addingTimeInterval(15) {
                    fajrTargets.append((fireDate, dayISO))
                }
            }

            if preferences.suhoorAlarmEnabled {
                let suhoorDate = schedule.fajr.addingTimeInterval(-Double(preferences.suhoorOffsetMinutesBeforeFajr) * 60)
                if suhoorDate > now.addingTimeInterval(15) {
                    suhoorTargets.append((suhoorDate, dayISO))
                }
            }
        }

        nextArmedFajrTime = fajrTargets.first?.0
        nextArmedSuhoorTime = suhoorTargets.first?.0

        if authorizationState != .authorized {
            lastSyncDescription = "Tap Enable AlarmKit to arm Silent-Mode wake"
            return
        }

        isScheduling = true
        defer { isScheduling = false }

        cancelTrackedAlarms()

        var newlyScheduledIDs: [UUID] = []

        for (fireDate, dayISO) in fajrTargets.prefix(7) {
            let alarmID = UUID()
            do {
                _ = try await AlarmKitBridge.scheduleFixedAlarm(
                    id: alarmID,
                    fireDate: fireDate,
                    kind: .fajr,
                    title: "Fajr — Time to Rise",
                    label: "Fajr Alarm",
                    mission: preferences.wakeMission,
                    dayISO: dayISO,
                    failsafeEnabled: preferences.failsafeReRingEnabled
                )
                newlyScheduledIDs.append(alarmID)
            } catch {
                lastErrorMessage = "Could not arm Fajr alarm: \(error.localizedDescription)"
            }
        }

        for (suhoorDate, dayISO) in suhoorTargets.prefix(7) {
            let alarmID = UUID()
            do {
                _ = try await AlarmKitBridge.scheduleFixedAlarm(
                    id: alarmID,
                    fireDate: suhoorDate,
                    kind: .suhoor,
                    title: "Suhoor — Pre-Fajr Window",
                    label: "Suhoor Alarm",
                    mission: .tapAwake,
                    dayISO: dayISO,
                    failsafeEnabled: false
                )
                newlyScheduledIDs.append(alarmID)
            } catch {
                lastErrorMessage = "Could not arm Suhoor alarm: \(error.localizedDescription)"
            }
        }

        saveTrackedIDs(newlyScheduledIDs)
        refreshExistingAlarms()

        if let nextFajr = nextArmedFajrTime {
            lastSyncDescription = "Armed \(newlyScheduledIDs.count) upcoming alarms • Next \(FajrDateFormatting.timeString(nextFajr))"
        } else {
            lastSyncDescription = "Armed \(newlyScheduledIDs.count) upcoming alarms"
        }
    }

    /// Fires a real iOS 26 AlarmKit 5-second test timer (with live UI countdown and
    /// Wake Mission handoff so both physical devices and Simulators verify end-to-end).
    public func scheduleFiveSecondTestAlarm(
        mission: WakeMissionType,
        failsafeEnabled: Bool,
        onTestReadyToOpenMission: @escaping @MainActor () -> Void
    ) async {
        lastErrorMessage = nil
        SharedAlarmStateStore.resetMissionCompletionForTesting()
        SharedAlarmStateStore.pendingMissionType = mission

        if authorizationState == .notDetermined {
            _ = await requestAuthorization()
        }

        let testID = UUID()
        let todayISO = SharedAlarmStateStore.isoDayString()

        if authorizationState == .authorized {
            do {
                _ = try await AlarmKitBridge.scheduleTimerAlarm(
                    id: testID,
                    duration: 5,
                    kind: .testFiveSecond,
                    title: "FajrClub 5s Silent-Mode Test",
                    countdownTitle: "FajrClub Test Alarm",
                    label: "5-Second Test",
                    mission: mission,
                    dayISO: todayISO,
                    failsafeEnabled: failsafeEnabled
                )
                activeTestAlarmID = testID
                refreshExistingAlarms()
            } catch {
                lastErrorMessage = "AlarmKit preview note: \(error.localizedDescription)"
            }
        } else {
            lastErrorMessage = "Running interactive preview — grant AlarmKit access on iPhone for full Silent-Mode audio."
        }

        testCountdownTask?.cancel()
        testCountdownTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for remaining in stride(from: 5, through: 1, by: -1) {
                self.testAlarmCountdownRemaining = remaining
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            self.testAlarmCountdownRemaining = nil
            HapticEngine.warning()
            onTestReadyToOpenMission()
        }
    }

    public func cancelFiveSecondTest() {
        testCountdownTask?.cancel()
        testAlarmCountdownRemaining = nil
        if let testID = activeTestAlarmID {
            try? AlarmManager.shared.cancel(id: testID)
            activeTestAlarmID = nil
            refreshExistingAlarms()
        }
    }

    /// Marks today's wake mission completed and cancels any active 30-second re-ring failsafe.
    public func completeWakeMissionAndCancelFailsafe() {
        if let failsafeID = SharedAlarmStateStore.activeFailsafeAlarmID {
            try? AlarmManager.shared.cancel(id: failsafeID)
        }
        if let testID = activeTestAlarmID {
            try? AlarmManager.shared.cancel(id: testID)
            activeTestAlarmID = nil
        }
        SharedAlarmStateStore.markMissionCompleted()
        for alarm in scheduledAlarms {
            switch alarm.state {
            case .alerting:
                try? AlarmManager.shared.stop(id: alarm.id)
            case .countdown, .paused:
                try? AlarmManager.shared.cancel(id: alarm.id)
            case .scheduled:
                break
            @unknown default:
                break
            }
        }
        refreshExistingAlarms()
    }

    /// Emergency in-app disarm for failsafe re-ring safety.
    public func emergencyDisarmFailsafe() {
        if let failsafeID = SharedAlarmStateStore.activeFailsafeAlarmID {
            try? AlarmManager.shared.cancel(id: failsafeID)
        }
        if let testID = activeTestAlarmID {
            try? AlarmManager.shared.cancel(id: testID)
            activeTestAlarmID = nil
        }
        SharedAlarmStateStore.markMissionCompleted()
        refreshExistingAlarms()
    }

    private func cancelTrackedAlarms() {
        for id in loadTrackedIDs() {
            try? AlarmManager.shared.cancel(id: id)
        }
        saveTrackedIDs([])
    }

    private func loadTrackedIDs() -> [UUID] {
        guard let raw = AppConstants.sharedDefaults.stringArray(forKey: trackedIDsKey) else {
            return []
        }
        return raw.compactMap(UUID.init(uuidString:))
    }

    private func saveTrackedIDs(_ ids: [UUID]) {
        AppConstants.sharedDefaults.set(ids.map(\.uuidString), forKey: trackedIDsKey)
    }

    private func startObserving() {
        let updates = Task { [weak self] in
            for await alarms in AlarmManager.shared.alarmUpdates {
                if Task.isCancelled { break }
                await MainActor.run {
                    self?.scheduledAlarms = alarms
                }
            }
        }
        let auth = Task { [weak self] in
            for await state in AlarmManager.shared.authorizationUpdates {
                if Task.isCancelled { break }
                await MainActor.run {
                    self?.authorizationState = state
                }
            }
        }
        taskBag.store(updates)
        taskBag.store(auth)
    }
}

private final class CancellableTaskBag: @unchecked Sendable {
    private let lock = NSLock()
    private var tasks: [Task<Void, Never>] = []

    func store(_ task: Task<Void, Never>) {
        lock.lock()
        tasks.append(task)
        lock.unlock()
    }

    deinit {
        lock.lock()
        let toCancel = tasks
        tasks.removeAll()
        lock.unlock()
        for task in toCancel {
            task.cancel()
        }
    }
}
