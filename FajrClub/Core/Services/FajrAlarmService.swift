import ActivityKit
import AlarmKit
import AppIntents
import AudioToolbox
import AVFoundation
import Foundation
import Observation
import SwiftUI

/// Non-isolated bridge isolating non-Sendable AlarmManager / AlarmConfiguration calls
/// cleanly from @MainActor UI state under Swift 6 strict concurrency.
private enum AlarmKitBridge {
    static func requestAuthorization() async throws -> AlarmManager.AuthorizationState {
        try await AlarmManager.shared.requestAuthorization()
    }

    static func alertSound(for tone: AlarmTone) -> AlertConfiguration.AlertSound {
        if let filename = tone.bundledResourceName,
           Bundle.main.url(forResource: (filename as NSString).deletingPathExtension, withExtension: (filename as NSString).pathExtension) != nil {
            return .named(filename)
        }
        return .default
    }

    static func scheduleFixedAlarm(
        id: UUID,
        fireDate: Date,
        kind: FajrAlarmMetadata.Kind,
        title: String,
        label: String,
        mission: WakeMissionType,
        dayISO: String,
        failsafeEnabled: Bool,
        failsafeValidUntilEpoch: TimeInterval = 0,
        tone: AlarmTone
    ) async throws -> Alarm? {
        // Defensive guard: never hand AlarmKit a past or near-immediate fixed date.
        guard fireDate > Date.now.addingTimeInterval(15) else {
            return nil
        }

        let usesMission = kind.usesWakeMission && mission != .none
        let presentation = makePresentation(
            title: LocalizedStringResource(stringLiteral: title),
            countdownTitle: nil,
            mission: usesMission ? mission : nil
        )
        let metadata = FajrAlarmMetadata(
            kind: kind,
            label: label,
            mission: mission,
            prayerDateISO: dayISO,
            failsafeEnabled: usesMission && failsafeEnabled
        )
        let attributes = AlarmAttributes<FajrAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: FajrTheme.horizonGold
        )
        let stopIntent: (any LiveActivityIntent)? = (usesMission && failsafeEnabled && failsafeValidUntilEpoch > 0)
            ? AlarmStoppedFailsafeIntent(
                prayerDateISO: dayISO,
                mission: mission,
                failsafeEnabled: true,
                validUntilEpoch: failsafeValidUntilEpoch
            )
            : nil
        let secondaryIntent: (any LiveActivityIntent)? = usesMission
            ? StartWakeMissionIntent(
                alarmID: id.uuidString,
                mission: mission
            )
            : nil

        let configuration = AlarmManager.AlarmConfiguration<FajrAlarmMetadata>.alarm(
            schedule: .fixed(fireDate),
            attributes: attributes,
            stopIntent: stopIntent,
            secondaryIntent: secondaryIntent,
            sound: alertSound(for: tone)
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
        failsafeEnabled: Bool,
        tone: AlarmTone
    ) async throws -> Alarm {
        let usesMission = kind.usesWakeMission && mission != .none
        let presentation = makePresentation(
            title: LocalizedStringResource(stringLiteral: title),
            countdownTitle: LocalizedStringResource(stringLiteral: countdownTitle),
            mission: usesMission ? mission : nil
        )
        let metadata = FajrAlarmMetadata(
            kind: kind,
            label: label,
            mission: mission,
            prayerDateISO: dayISO,
            failsafeEnabled: usesMission && failsafeEnabled
        )
        let attributes = AlarmAttributes<FajrAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: FajrTheme.horizonGold
        )
        let validUntil = Date.now.addingTimeInterval(max(180, duration + 120)).timeIntervalSince1970
        let stopIntent: (any LiveActivityIntent)? = (usesMission && failsafeEnabled)
            ? AlarmStoppedFailsafeIntent(
                prayerDateISO: dayISO,
                mission: mission,
                failsafeEnabled: true,
                validUntilEpoch: validUntil
            )
            : nil
        let secondaryIntent: (any LiveActivityIntent)? = usesMission
            ? StartWakeMissionIntent(
                alarmID: id.uuidString,
                mission: mission
            )
            : nil

        let configuration = AlarmManager.AlarmConfiguration<FajrAlarmMetadata>.timer(
            duration: duration,
            attributes: attributes,
            stopIntent: stopIntent,
            secondaryIntent: secondaryIntent,
            sound: alertSound(for: tone)
        )
        return try await AlarmManager.shared.schedule(id: id, configuration: configuration)
    }

    private static func makePresentation(
        title: LocalizedStringResource,
        countdownTitle: LocalizedStringResource?,
        mission: WakeMissionType?
    ) -> AlarmPresentation {
        let wakeButton: AlarmButton? = mission.map { activeMission in
            AlarmButton(
                text: "Wake Mission",
                textColor: FajrTheme.obsidian,
                systemImageName: activeMission.sfSymbol
            )
        }
        let secondaryBehavior: AlarmPresentation.Alert.SecondaryButtonBehavior? = wakeButton != nil ? .custom : nil

        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(
                title: title,
                secondaryButton: wakeButton,
                secondaryButtonBehavior: secondaryBehavior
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
                secondaryButtonBehavior: secondaryBehavior
            )
        }

        let countdown = countdownTitle.map { AlarmPresentation.Countdown(title: $0) }
        return AlarmPresentation(alert: alert, countdown: countdown)
    }
}

/// Native iOS 26 AlarmKit scheduler for Silent-Mode Fajr, Suhoor, Tahajjud, and daily prayer alarms,
/// custom Wake Mission AppIntent triggers, 30-second re-ring failsafes, tone preview, and 5-second test mode.
@MainActor
@Observable
public final class FajrAlarmService {
    public private(set) var authorizationState: AlarmManager.AuthorizationState = .notDetermined
    public private(set) var scheduledAlarms: [Alarm] = []
    public private(set) var nextArmedFajrTime: Date?
    public private(set) var nextArmedSuhoorTime: Date?
    public private(set) var nextArmedTahajjudTime: Date?
    public private(set) var lastSyncDescription: String = "Not armed yet"
    public private(set) var lastErrorMessage: String?
    public private(set) var testAlarmCountdownRemaining: Int?
    public private(set) var isScheduling: Bool = false
    public private(set) var previewingTone: AlarmTone?

    private let trackedIDsKey = "fajrclub.alarm.trackedScheduledIDs"
    private let syncedFingerprintKey = "fajrclub.alarm.lastSyncedFingerprint"
    private var activeTestAlarmID: UUID?
    private let taskBag = CancellableTaskBag()
    private var testCountdownTask: Task<Void, Never>?
    private var previewPlayer: AVAudioPlayer?
    private var previewStopTask: Task<Void, Never>?
    private var isSyncInFlight = false
    private var pendingResyncRequest: (engine: PrayerEngine, location: PrayerLocation, preferences: UserPreferences, isPro: Bool, now: Date)?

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

    /// Plays a short preview of a custom dawn alarm tone right inside Settings/Alarm.
    public func toggleTonePreview(_ tone: AlarmTone) {
        if previewingTone == tone {
            stopTonePreview()
            return
        }
        stopTonePreview()

        guard let filename = tone.bundledResourceName,
              let url = Bundle.main.url(
                forResource: (filename as NSString).deletingPathExtension,
                withExtension: (filename as NSString).pathExtension
              ) else {
            AudioServicesPlaySystemSound(1005)
            return
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.play()
            previewPlayer = player
            previewingTone = tone
            previewStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled {
                    self?.stopTonePreview()
                }
            }
        } catch {
            lastErrorMessage = "Could not play tone preview."
        }
    }

    public func stopTonePreview() {
        previewStopTask?.cancel()
        previewStopTask = nil
        previewPlayer?.stop()
        previewPlayer = nil
        previewingTone = nil
    }

    /// Cancels stale or orphaned FajrClub rolling alarms and schedules a fresh rolling queue
    /// of Fajr, Suhoor, Tahajjud, and optional daily prayer Silent-Mode alarms.
    /// Serialized and fingerprinted so concurrent foreground syncs never race or thrash AlarmKit.
    public func syncRollingSchedule(
        engine: PrayerEngine,
        location: PrayerLocation,
        preferences: UserPreferences,
        isPro: Bool = true,
        now: Date = .now
    ) async {
        if isSyncInFlight {
            pendingResyncRequest = (engine, location, preferences, isPro, now)
            return
        }
        isSyncInFlight = true
        defer { isSyncInFlight = false }

        await performRollingSync(
            engine: engine,
            location: location,
            preferences: preferences,
            isPro: isPro,
            now: now
        )

        while let queued = pendingResyncRequest {
            pendingResyncRequest = nil
            await performRollingSync(
                engine: queued.engine,
                location: queued.location,
                preferences: queued.preferences,
                isPro: queued.isPro,
                now: queued.now
            )
        }
    }

    private func performRollingSync(
        engine: PrayerEngine,
        location: PrayerLocation,
        preferences: UserPreferences,
        isPro: Bool,
        now: Date
    ) async {
        let effectiveFailsafe = preferences.failsafeReRingEnabled && isPro
        let effectiveMission: WakeMissionType = (preferences.wakeMission.isPro && !isPro) ? .tapAwake : preferences.wakeMission
        let effectiveSuhoor = preferences.suhoorAlarmEnabled && isPro
        let effectiveTahajjud = preferences.tahajjudAlarmEnabled && isPro
        let effectiveExtraPrayers: Set<Prayer> = isPro
            ? preferences.extraPrayerAlarms.subtracting([.fajr])
            : []

        SharedAlarmStateStore.isFailsafeEnabled = effectiveFailsafe
        lastErrorMessage = nil

        if preferences.excusedModeEnabled && preferences.pauseAlarmsWhenExcused {
            cancelAllManagedAlarms(preservingTestID: activeTestAlarmID)
            saveSyncedFingerprint(nil)
            nextArmedFajrTime = nil
            nextArmedSuhoorTime = nil
            nextArmedTahajjudTime = nil
            lastSyncDescription = "Alarms paused during Excused Mode"
            return
        }

        let anyEnabled = preferences.fajrAlarmEnabled
            || effectiveSuhoor
            || effectiveTahajjud
            || !effectiveExtraPrayers.isEmpty

        guard anyEnabled else {
            cancelAllManagedAlarms(preservingTestID: activeTestAlarmID)
            saveSyncedFingerprint(nil)
            nextArmedFajrTime = nil
            nextArmedSuhoorTime = nil
            nextArmedTahajjudTime = nil
            lastSyncDescription = "Silent-Mode Fajr alarm paused"
            return
        }

        // Include yesterday (-1) so enabling Tahajjud after midnight (e.g. 12:30 AM)
        // still captures tonight's Last Third of Night before Fajr.
        let upcomingDays = (-1..<7).compactMap { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: now)
        }

        let minimumFutureDate = now.addingTimeInterval(60)
        var fajrTargets: [(fireDate: Date, dayISO: String, failsafeValidUntilEpoch: TimeInterval)] = []
        var suhoorTargets: [(Date, String)] = []
        var tahajjudTargets: [(Date, String)] = []
        var extraPrayerTargets: [(Prayer, Date, String)] = []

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
                if fireDate > minimumFutureDate {
                    let ninetyMinutesLater = fireDate.addingTimeInterval(90 * 60)
                    let shortlyAfterSunrise = schedule.sunrise.addingTimeInterval(15 * 60)
                    let validUntil = max(
                        fireDate.addingTimeInterval(30 * 60),
                        min(ninetyMinutesLater, shortlyAfterSunrise)
                    )
                    fajrTargets.append((fireDate, dayISO, validUntil.timeIntervalSince1970))
                }
            }

            if effectiveSuhoor {
                let suhoorDate = schedule.fajr.addingTimeInterval(-Double(preferences.suhoorOffsetMinutesBeforeFajr) * 60)
                if suhoorDate > minimumFutureDate {
                    suhoorTargets.append((suhoorDate, dayISO))
                }
            }

            if effectiveTahajjud {
                let tahajjudDate = schedule.lastThirdOfNight
                if tahajjudDate > minimumFutureDate {
                    tahajjudTargets.append((tahajjudDate, SharedAlarmStateStore.isoDayString(for: tahajjudDate)))
                }
            }

            if !effectiveExtraPrayers.isEmpty && extraPrayerTargets.count < 12 {
                for prayer in Prayer.allCases where effectiveExtraPrayers.contains(prayer) {
                    let prayerDate = schedule.time(for: prayer)
                    if prayerDate > minimumFutureDate {
                        extraPrayerTargets.append((prayer, prayerDate, dayISO))
                    }
                }
            }
        }

        let cappedFajr = Array(fajrTargets.prefix(7))
        let cappedSuhoor = Array(suhoorTargets.prefix(7))
        let cappedTahajjud = Array(tahajjudTargets.prefix(5))
        let cappedExtra = Array(extraPrayerTargets.prefix(12))

        nextArmedFajrTime = cappedFajr.first?.fireDate
        nextArmedSuhoorTime = cappedSuhoor.first?.0
        nextArmedTahajjudTime = cappedTahajjud.first?.0

        if authorizationState != .authorized {
            lastSyncDescription = "Allow alarm access so Fajr can ring through Silent Mode"
            return
        }

        // Sweep any stuck/stale alerting alarms (e.g., iOS 26 ghost-dismissed morning alarms)
        reconcileStaleAlertingAlarms(now: now)

        let desiredFingerprint = scheduleFingerprint(
            fajrTargets: cappedFajr,
            suhoorTargets: cappedSuhoor,
            tahajjudTargets: cappedTahajjud,
            extraPrayerTargets: cappedExtra,
            mission: effectiveMission,
            failsafeEnabled: effectiveFailsafe,
            tone: preferences.alarmTone
        )

        if isLiveAlarmQueueAlreadySynced(fingerprint: desiredFingerprint) {
            refreshExistingAlarms()
            let count = loadTrackedIDs().count
            if let nextFajr = nextArmedFajrTime {
                lastSyncDescription = "\(count) alarms scheduled · Next Fajr at \(FajrDateFormatting.timeString(nextFajr))"
            } else {
                lastSyncDescription = "\(count) alarms scheduled"
            }
            return
        }

        isScheduling = true
        defer { isScheduling = false }

        cancelAllManagedAlarms(preservingTestID: activeTestAlarmID)
        try? await Task.sleep(for: .milliseconds(60))

        var newlyScheduledIDs: [UUID] = []

        for target in cappedFajr {
            let alarmID = UUID()
            do {
                if try await AlarmKitBridge.scheduleFixedAlarm(
                    id: alarmID,
                    fireDate: target.fireDate,
                    kind: .fajr,
                    title: "Fajr",
                    label: "Fajr Alarm",
                    mission: effectiveMission,
                    dayISO: target.dayISO,
                    failsafeEnabled: effectiveFailsafe,
                    failsafeValidUntilEpoch: target.failsafeValidUntilEpoch,
                    tone: preferences.alarmTone
                ) != nil {
                    newlyScheduledIDs.append(alarmID)
                }
            } catch {
                lastErrorMessage = "Could not arm Fajr alarm: \(error.localizedDescription)"
            }
        }

        for (suhoorDate, dayISO) in cappedSuhoor {
            let alarmID = UUID()
            do {
                if try await AlarmKitBridge.scheduleFixedAlarm(
                    id: alarmID,
                    fireDate: suhoorDate,
                    kind: .suhoor,
                    title: "Suhoor",
                    label: "Suhoor Alarm",
                    mission: .tapAwake,
                    dayISO: dayISO,
                    failsafeEnabled: false,
                    tone: preferences.alarmTone
                ) != nil {
                    newlyScheduledIDs.append(alarmID)
                }
            } catch {
                lastErrorMessage = "Could not arm Suhoor alarm: \(error.localizedDescription)"
            }
        }

        for (tahajjudDate, dayISO) in cappedTahajjud {
            let alarmID = UUID()
            do {
                if try await AlarmKitBridge.scheduleFixedAlarm(
                    id: alarmID,
                    fireDate: tahajjudDate,
                    kind: .tahajjud,
                    title: "Tahajjud",
                    label: "Tahajjud Alarm",
                    mission: .tapAwake,
                    dayISO: dayISO,
                    failsafeEnabled: false,
                    tone: preferences.alarmTone
                ) != nil {
                    newlyScheduledIDs.append(alarmID)
                }
            } catch {
                lastErrorMessage = "Could not arm Tahajjud alarm: \(error.localizedDescription)"
            }
        }

        for (prayer, prayerDate, dayISO) in cappedExtra {
            let alarmID = UUID()
            do {
                if try await AlarmKitBridge.scheduleFixedAlarm(
                    id: alarmID,
                    fireDate: prayerDate,
                    kind: .dailyPrayer,
                    title: prayer.displayName,
                    label: "\(prayer.displayName) Alarm",
                    mission: .tapAwake,
                    dayISO: dayISO,
                    failsafeEnabled: false,
                    tone: preferences.alarmTone
                ) != nil {
                    newlyScheduledIDs.append(alarmID)
                }
            } catch {
                lastErrorMessage = "Could not arm \(prayer.displayName) alarm: \(error.localizedDescription)"
            }
        }

        saveTrackedIDs(newlyScheduledIDs)
        saveSyncedFingerprint(lastErrorMessage == nil ? desiredFingerprint : nil)
        refreshExistingAlarms()

        if let nextFajr = nextArmedFajrTime {
            lastSyncDescription = "\(newlyScheduledIDs.count) alarms scheduled · Next Fajr at \(FajrDateFormatting.timeString(nextFajr))"
        } else {
            lastSyncDescription = "\(newlyScheduledIDs.count) alarms scheduled"
        }
    }

    /// Fires a real iOS 26 AlarmKit 5-second test timer (with live UI countdown and
    /// Wake Mission handoff so both physical devices and Simulators verify end-to-end).
    public func scheduleFiveSecondTestAlarm(
        mission: WakeMissionType,
        failsafeEnabled: Bool,
        tone: AlarmTone = .dawnHorizon,
        onTestReadyToOpenMission: @escaping @MainActor () -> Void
    ) async {
        lastErrorMessage = nil
        stopTonePreview()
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
                    title: "FajrClub Test Alarm",
                    countdownTitle: "Test Alarm",
                    label: "Test Alarm",
                    mission: mission,
                    dayISO: todayISO,
                    failsafeEnabled: failsafeEnabled,
                    tone: tone
                )
                activeTestAlarmID = testID
                refreshExistingAlarms()
            } catch {
                lastErrorMessage = "Could not start test alarm: \(error.localizedDescription)"
            }
        } else {
            lastErrorMessage = "Running interactive preview. Allow alarm access to test Silent-Mode audio."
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

    private func cancelAllManagedAlarms(preservingTestID: UUID?) {
        var idsToCancel = Set(loadTrackedIDs())
        if let liveAlarms = try? AlarmManager.shared.alarms {
            for alarm in liveAlarms where alarm.id != preservingTestID {
                idsToCancel.insert(alarm.id)
            }
        }
        for id in idsToCancel {
            try? AlarmManager.shared.cancel(id: id)
        }
        saveTrackedIDs([])
    }

    private func reconcileStaleAlertingAlarms(now: Date) {
        guard let liveAlarms = try? AlarmManager.shared.alarms else { return }
        for alarm in liveAlarms where alarm.id != activeTestAlarmID {
            if alarm.state == .alerting {
                if case .fixed(let fireDate) = alarm.schedule,
                   now.timeIntervalSince(fireDate) > 15 * 60 {
                    try? AlarmManager.shared.cancel(id: alarm.id)
                }
            }
        }
    }

    private func isLiveAlarmQueueAlreadySynced(fingerprint: String) -> Bool {
        guard loadSyncedFingerprint() == fingerprint else { return false }
        let tracked = Set(loadTrackedIDs())
        guard !tracked.isEmpty, let liveAlarms = try? AlarmManager.shared.alarms else { return false }
        let managedLive = liveAlarms.filter { $0.id != activeTestAlarmID }
        guard managedLive.count == tracked.count else { return false }
        return managedLive.allSatisfy { tracked.contains($0.id) && $0.state == .scheduled }
    }

    private func scheduleFingerprint(
        fajrTargets: [(fireDate: Date, dayISO: String, failsafeValidUntilEpoch: TimeInterval)],
        suhoorTargets: [(Date, String)],
        tahajjudTargets: [(Date, String)],
        extraPrayerTargets: [(Prayer, Date, String)],
        mission: WakeMissionType,
        failsafeEnabled: Bool,
        tone: AlarmTone
    ) -> String {
        let f = fajrTargets.map { "\(Int($0.fireDate.timeIntervalSince1970)):\($0.dayISO)" }.joined(separator: ",")
        let s = suhoorTargets.map { "\(Int($0.0.timeIntervalSince1970))" }.joined(separator: ",")
        let t = tahajjudTargets.map { "\(Int($0.0.timeIntervalSince1970))" }.joined(separator: ",")
        let e = extraPrayerTargets.map { "\($0.0.rawValue):\(Int($0.1.timeIntervalSince1970))" }.joined(separator: ",")
        return "v2|\(mission.rawValue)|\(failsafeEnabled)|\(tone.rawValue)|F=\(f)|S=\(s)|T=\(t)|E=\(e)"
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

    private func loadSyncedFingerprint() -> String? {
        AppConstants.sharedDefaults.string(forKey: syncedFingerprintKey)
    }

    private func saveSyncedFingerprint(_ value: String?) {
        if let value {
            AppConstants.sharedDefaults.set(value, forKey: syncedFingerprintKey)
        } else {
            AppConstants.sharedDefaults.removeObject(forKey: syncedFingerprintKey)
        }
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
