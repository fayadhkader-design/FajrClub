import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import Observation

/// Manages individual-mode Apple Screen Time (`FamilyControls`, `ManagedSettings`, `DeviceActivity`)
/// shielding for Pre-Fajr Bedtime Wind-Down and daily Salah Focus Windows.
/// Strictly on-device: opaque tokens never leave the iPhone.
@MainActor
@Observable
public final class FocusShieldService {
    public private(set) var authorizationStatus: AuthorizationStatus = .notDetermined
    public private(set) var isShieldEngaged: Bool = false
    public private(set) var activeReason: ShieldReason?
    public private(set) var statusMessage: String?
    public private(set) var activeScheduleCount: Int = 0

    public var config: FocusShieldConfig {
        didSet {
            FocusShieldStateStore.saveConfig(config)
        }
    }

    public var selection: FamilyActivitySelection {
        didSet {
            FocusShieldStateStore.saveSelection(selection)
        }
    }

    private let activityCenter = DeviceActivityCenter()

    public init() {
        self.config = FocusShieldStateStore.loadConfig()
        self.selection = FocusShieldStateStore.loadSelection()
        refreshState()
    }

    public var isAuthorized: Bool {
        authorizationStatus == .approved
    }

    public var selectionSummary: FocusShieldSelectionSummary {
        FocusShieldStateStore.summary(for: selection)
    }

    public func refreshState() {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        isShieldEngaged = FocusShieldStateStore.isShieldEngaged
        activeReason = FocusShieldStateStore.activeReason
        activeScheduleCount = activityCenter.activities.count
    }

    /// Requests adult self-directed `.individual` FamilyControls authorization.
    public func requestAuthorization() async -> Bool {
        statusMessage = nil
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            refreshState()
            if isAuthorized {
                statusMessage = "Screen Time Focus Shield authorized."
                HapticEngine.success()
            }
            return isAuthorized
        } catch {
            refreshState()
            statusMessage = "Screen Time permission was not granted: \(error.localizedDescription)"
            return false
        }
    }

    /// Saves a newly picked app/category selection while enforcing Anti-Pay-to-Pray limits
    /// (Free Forever = 1 individual app; Pro = unlimited apps, categories & web domains).
    /// Returns `false` if the selection requires Pro so the caller can show `PaywallView`.
    @discardableResult
    public func applySelection(_ candidate: FamilyActivitySelection, isPro: Bool) -> Bool {
        let summary = FocusShieldStateStore.summary(for: candidate)
        if !isPro && summary.exceedsFreeLimit {
            statusMessage = summary.proUpgradeReason
                ?? "Free includes 1 individual app. Upgrade to FajrClub Pro for unlimited apps & categories."
            return false
        }
        selection = candidate
        FocusShieldStateStore.cachedIsPro = isPro
        statusMessage = summary.isEmpty
            ? "No apps currently selected for shielding."
            : "Selected \(summary.totalCount) item\(summary.totalCount == 1 ? "" : "s") for Focus Shield."
        return true
    }

    /// Re-registers DeviceActivityMonitor intervals for Pre-Fajr Bedtime and daily Salah Windows.
    /// Note: iOS DeviceActivitySchedule enforces a minimum 15-minute window length.
    public func syncSchedules(
        todaySchedule: PrayerSchedule,
        tomorrowSchedule: PrayerSchedule,
        isPro: Bool,
        excusedPaused: Bool = false,
        fajrOffsetMinutes: Int = 0
    ) {
        FocusShieldStateStore.cachedIsPro = isPro
        stopAllMonitoring()

        if excusedPaused {
            FocusShieldStateStore.clearShield()
            refreshState()
            statusMessage = "Paused during Excused Mode."
            return
        }

        guard isAuthorized else {
            activeScheduleCount = 0
            return
        }

        guard !selectionSummary.isEmpty else {
            activeScheduleCount = 0
            return
        }

        let calendar = Calendar.current
        var registered = 0

        if config.bedtimeShieldEnabled {
            let start: DateComponents
            if config.syncBedtimeToFajr && isPro {
                let fajrAlarm = tomorrowSchedule.fajr.addingTimeInterval(Double(fajrOffsetMinutes) * 60)
                let dynamicBedtime = FajrBedtimeCalculator.bedtime(
                    forFajrAlarm: fajrAlarm,
                    cycles: config.sleepCycleTarget
                )
                start = calendar.dateComponents([.hour, .minute], from: dynamicBedtime)
            } else {
                start = DateComponents(hour: config.bedtimeHour, minute: config.bedtimeMinute)
            }
            let fajrComps = calendar.dateComponents([.hour, .minute], from: tomorrowSchedule.fajr)
            let schedule = DeviceActivitySchedule(
                intervalStart: start,
                intervalEnd: fajrComps,
                repeats: true
            )
            do {
                try activityCenter.startMonitoring(.bedtimePreFajr, during: schedule)
                registered += 1
            } catch {
                statusMessage = "Could not schedule Pre-Fajr Bedtime Shield: \(error.localizedDescription)"
            }
        }

        if config.salahWindowEnabled {
            let durationMinutes = max(15, config.salahWindowMinutes)
            for prayer in Prayer.allCases where config.shieldedPrayers.contains(prayer) {
                let startDate = todaySchedule.time(for: prayer)
                let endDate = startDate.addingTimeInterval(Double(durationMinutes) * 60)
                let startComps = calendar.dateComponents([.hour, .minute], from: startDate)
                let endComps = calendar.dateComponents([.hour, .minute], from: endDate)
                let schedule = DeviceActivitySchedule(
                    intervalStart: startComps,
                    intervalEnd: endComps,
                    repeats: true
                )
                do {
                    try activityCenter.startMonitoring(.salahWindow(for: prayer), during: schedule)
                    registered += 1
                } catch {
                    statusMessage = "Could not arm \(prayer.displayName) Focus Window: \(error.localizedDescription)"
                }
            }
        }

        activeScheduleCount = registered
        if registered > 0 {
            statusMessage = "Armed \(registered) automatic Focus Shield window\(registered == 1 ? "" : "s")."
        }
    }

    public func stopAllMonitoring() {
        let allNames: [DeviceActivityName] = [.bedtimePreFajr] + Prayer.allCases.map { .salahWindow(for: $0) }
        activityCenter.stopMonitoring(allNames)
        activeScheduleCount = 0
    }

    /// Immediately engages the shield so users can start a focus session or verify shielding right away.
    public func engageManualShield(isPro: Bool) {
        guard isAuthorized else {
            statusMessage = "Authorize Screen Time first to engage Focus Shield."
            return
        }
        guard !selectionSummary.isEmpty else {
            statusMessage = "Pick at least 1 distracting app first."
            return
        }
        FocusShieldStateStore.applyShield(reason: .manualFocus, isPro: isPro)
        refreshState()
        statusMessage = "Salah Focus Shield engaged."
        HapticEngine.medium()
    }

    /// Lifts an active shield, enforcing the rotating 4-digit Accountability Partner code when strict mode is on.
    @discardableResult
    public func liftShield(
        partnerCodeInput: String? = nil,
        useEmergencyOverride: Bool = false,
        now: Date = .now
    ) -> Bool {
        if config.strictPartnerUnlockEnabled && isShieldEngaged {
            if useEmergencyOverride {
                let todayISO = FocusShieldConfig.todayISOString(for: now)
                guard config.canUseEmergencyOverride(todayISO: todayISO) else {
                    statusMessage = "Today's emergency override has already been used. Ask your partner for the rotating 4-digit code."
                    HapticEngine.warning()
                    return false
                }
                config.lastEmergencyOverrideDateISO = todayISO
                FocusShieldStateStore.clearShield()
                refreshState()
                statusMessage = "Emergency override applied for today. Focus Shield lifted."
                HapticEngine.success()
                return true
            }

            let candidate = partnerCodeInput ?? ""
            guard AccountabilityCodeGenerator.verify(
                input: candidate,
                seed: config.partnerPairingSeed,
                at: now
            ) else {
                statusMessage = "Invalid 4-digit accountability code. Ask your partner for their current code."
                HapticEngine.warning()
                return false
            }
        }

        FocusShieldStateStore.clearShield()
        refreshState()
        statusMessage = "Focus Shield lifted."
        HapticEngine.success()
        return true
    }

    /// Automatically clears active Salah shields when the user completes their prayer check-in
    /// or finishes their Fajr Wake Mission (unless strict partner unlock is enabled).
    public func liftAfterPrayerCheckInIfAllowed() {
        guard isShieldEngaged, !config.strictPartnerUnlockEnabled else { return }
        FocusShieldStateStore.clearShield()
        refreshState()
    }

    public func regeneratePartnerSeed() {
        config.partnerPairingSeed = AccountabilityCodeGenerator.generateSeed()
        statusMessage = "Generated new partner pairing seed: \(config.partnerPairingSeed)"
        HapticEngine.light()
    }
}
