import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import SwiftUI

public extension Notification.Name {
    static let fajrClubTriggerWakeMission = Notification.Name("com.fajrclub.notification.triggerWakeMission")
}

/// Custom Lock Screen / Dynamic Island AppIntent launched when the user taps
/// "Wake Mission" on an iOS 26 AlarmKit alert. Opens FajrClub directly into the
/// interactive Wake Mission sheet and stops the ringing tone.
public struct StartWakeMissionIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start Fajr Wake Mission"
    public static let description = IntentDescription("Opens FajrClub to complete your chosen Fajr wake mission and cancel the 30-second failsafe.")
    public static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Alarm ID")
    public var alarmID: String

    @Parameter(title: "Mission Type")
    public var missionRawValue: String

    public init() {
        self.alarmID = ""
        self.missionRawValue = WakeMissionType.morningDhikr.rawValue
    }

    public init(alarmID: String, mission: WakeMissionType) {
        self.alarmID = alarmID
        self.missionRawValue = mission.rawValue
    }

    public func perform() async throws -> some IntentResult {
        let mission = WakeMissionType(rawValue: missionRawValue) ?? .morningDhikr
        SharedAlarmStateStore.pendingMissionType = mission
        SharedAlarmStateStore.pendingMissionTrigger = true

        if let uuid = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.stop(id: uuid)
        }

        await MainActor.run {
            NotificationCenter.default.post(name: .fajrClubTriggerWakeMission, object: mission.rawValue)
        }

        return .result()
    }
}

/// Background AppIntent attached to AlarmKit's `stopIntent`.
/// Because iOS 26 always presents a system Stop button on the Lock Screen, this intent
/// verifies whether the user completed their Wake Mission; if dismissed early, it arms
/// a 30-second re-ring failsafe timer (capped safely at 3 re-rings).
public struct AlarmStoppedFailsafeIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Fajr Alarm Failsafe Check"
    public static let description = IntentDescription("Checks whether the Fajr wake mission was completed and arms a 30-second re-ring failsafe if skipped.")
    public static var supportedModes: IntentModes { .background }

    @Parameter(title: "Prayer Date")
    public var prayerDateISO: String

    @Parameter(title: "Mission Type")
    public var missionRawValue: String

    @Parameter(title: "Failsafe Enabled")
    public var failsafeEnabled: Bool

    @Parameter(title: "Failsafe Window End")
    public var validUntilEpoch: Double

    public init() {
        self.prayerDateISO = SharedAlarmStateStore.isoDayString()
        self.missionRawValue = WakeMissionType.morningDhikr.rawValue
        self.failsafeEnabled = true
        self.validUntilEpoch = 0
    }

    public init(
        prayerDateISO: String,
        mission: WakeMissionType,
        failsafeEnabled: Bool,
        validUntilEpoch: TimeInterval
    ) {
        self.prayerDateISO = prayerDateISO
        self.missionRawValue = mission.rawValue
        self.failsafeEnabled = failsafeEnabled
        self.validUntilEpoch = validUntilEpoch
    }

    /// Ensures a failsafe re-ring can only fire on its intended prayer day and before its
    /// expiration timestamp (e.g., within 90 min of Fajr / Sunrise), never hours later at noon.
    public static func isWithinFailsafeWindow(
        now: Date = .now,
        validUntilEpoch: TimeInterval,
        prayerDateISO: String
    ) -> Bool {
        guard validUntilEpoch > 0 else { return false }
        guard prayerDateISO == SharedAlarmStateStore.isoDayString(for: now) else { return false }
        return now.timeIntervalSince1970 <= validUntilEpoch
    }

    public func perform() async throws -> some IntentResult {
        let effectiveEnabled = failsafeEnabled && SharedAlarmStateStore.isFailsafeEnabled
        guard effectiveEnabled else {
            return .result()
        }

        guard Self.isWithinFailsafeWindow(
            now: .now,
            validUntilEpoch: validUntilEpoch,
            prayerDateISO: prayerDateISO
        ) else {
            // Stale or midday dismissal: never re-ring a Fajr failsafe outside its dawn window.
            SharedAlarmStateStore.pendingMissionTrigger = false
            return .result()
        }

        if SharedAlarmStateStore.isMissionCompleted(forDateISO: prayerDateISO) {
            return .result()
        }

        let retries = SharedAlarmStateStore.failsafeRetryCount(forDateISO: prayerDateISO)
        guard retries < 3 else {
            // Safety cap reached for this morning — prevent infinite lockout
            return .result()
        }

        let mission = WakeMissionType(rawValue: missionRawValue) ?? .morningDhikr
        let attemptNumber = SharedAlarmStateStore.incrementFailsafeRetryCount(forDateISO: prayerDateISO)
        SharedAlarmStateStore.pendingMissionType = mission
        SharedAlarmStateStore.pendingMissionTrigger = true

        let failsafeID = UUID()
        SharedAlarmStateStore.activeFailsafeAlarmID = failsafeID

        let wakeButton = AlarmButton(
            text: "Open Mission",
            textColor: Color(red: 0.043, green: 0.043, blue: 0.051),
            systemImageName: mission.sfSymbol
        )

        let alertPresentation: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alertPresentation = AlarmPresentation.Alert(
                title: "Fajr · Finish Wake Mission",
                secondaryButton: wakeButton,
                secondaryButtonBehavior: .custom
            )
        } else {
            let legacyStop = AlarmButton(
                text: "Stop",
                textColor: .white,
                systemImageName: "xmark.circle"
            )
            alertPresentation = AlarmPresentation.Alert(
                title: "Fajr · Finish Wake Mission",
                stopButton: legacyStop,
                secondaryButton: wakeButton,
                secondaryButtonBehavior: .custom
            )
        }

        let countdownPresentation = AlarmPresentation.Countdown(
            title: "Re-ringing in 30s"
        )

        let presentation = AlarmPresentation(
            alert: alertPresentation,
            countdown: countdownPresentation
        )

        let metadata = FajrAlarmMetadata(
            kind: .failsafeReRing,
            label: "Fajr Failsafe #\(attemptNumber)",
            mission: mission,
            prayerDateISO: prayerDateISO,
            failsafeEnabled: true
        )

        let attributes = AlarmAttributes<FajrAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: Color(red: 0.875, green: 0.627, blue: 0.369)
        )

        let failsafeSound: AlertConfiguration.AlertSound = {
            if let filename = SharedAlarmStateStore.selectedAlarmTone.bundledResourceName,
               Bundle.main.url(
                   forResource: (filename as NSString).deletingPathExtension,
                   withExtension: (filename as NSString).pathExtension
               ) != nil {
                return .named(filename)
            }
            return .default
        }()

        let configuration = AlarmManager.AlarmConfiguration<FajrAlarmMetadata>.timer(
            duration: 30,
            attributes: attributes,
            stopIntent: AlarmStoppedFailsafeIntent(
                prayerDateISO: prayerDateISO,
                mission: mission,
                failsafeEnabled: true,
                validUntilEpoch: validUntilEpoch
            ),
            secondaryIntent: StartWakeMissionIntent(
                alarmID: failsafeID.uuidString,
                mission: mission
            ),
            sound: failsafeSound
        )

        _ = try? await AlarmManager.shared.schedule(id: failsafeID, configuration: configuration)
        return .result()
    }
}
