import Foundation
import Observation
import SwiftData
import WidgetKit

public enum MainTab: Hashable, Sendable {
    case today
    case alarm
    case qibla
    case clubs
    case settings
}

/// Central @MainActor coordinator tying together local astronomy, CoreLocation/Qibla,
/// AlarmKit Silent-Mode scheduling, ActivityKit Live Activities, StoreKit 2, and MSA Clubs.
@MainActor
@Observable
public final class AppState {
    public let engine = PrayerEngine()
    public let locationService = LocationQiblaService()
    public let alarmService = FajrAlarmService()
    public let liveActivityService = LiveActivityService()
    public let subscriptionService = StoreKitSubscriptionService()
    public let clubService = FajrClubService()

    public var preferences: UserPreferences {
        didSet {
            UserPreferencesStore.save(preferences)
            locationService.manualLocationOverride = preferences.manualLocation
            recalculateSchedule()
        }
    }

    public var selectedTab: MainTab = .today
    public var showPaywall: Bool = false
    public var paywallContextHeadline: String = "Wake up for Fajr. Lock in for Ramadan."
    public var showWakeMissionSheet: Bool = false
    public var activeMissionType: WakeMissionType = .morningDhikr

    public private(set) var todaySchedule: PrayerSchedule
    public private(set) var tomorrowSchedule: PrayerSchedule
    public private(set) var nextPrayer: PrayerEntry
    public private(set) var ramadanState: RamadanCountdownState

    public init() {
        let loaded = UserPreferencesStore.load()
        self.preferences = loaded

        let initialLocation = loaded.manualLocation ?? SharedLastGPSLocationStore.load() ?? .chapelHill
        let computed = engine.nextPrayer(
            after: .now,
            location: initialLocation,
            method: loaded.calculationMethod,
            madhhab: loaded.asrMadhhab,
            highLatitudeRule: loaded.highLatitudeRule,
            adjustments: loaded.adjustments
        )
        self.todaySchedule = computed.today
        self.tomorrowSchedule = computed.tomorrow
        self.nextPrayer = computed.entry
        self.ramadanState = engine.ramadanCountdown(
            at: .now,
            today: computed.today,
            tomorrow: computed.tomorrow
        )

        self.locationService.manualLocationOverride = loaded.manualLocation
        self.locationService.onLocationChanged = { [weak self] _ in
            self?.recalculateSchedule()
            Task { @MainActor [weak self] in
                await self?.syncAlarms()
            }
        }
    }

    public func bootstrap() async {
        recalculateSchedule()
        await subscriptionService.loadProductsAndEntitlements()
        await clubService.loadJoinedClubs()
        if preferences.hasCompletedOnboarding {
            if preferences.manualLocation == nil && locationService.authorizationStatus == .authorizedWhenInUse {
                locationService.requestLocationPermissionAndFix()
            }
            await syncAlarms()
        }
        checkPendingMissionTrigger()
    }

    public func recalculateSchedule(now: Date = .now) {
        let computed = engine.nextPrayer(
            after: now,
            location: locationService.activeLocation,
            method: preferences.calculationMethod,
            madhhab: preferences.asrMadhhab,
            highLatitudeRule: preferences.highLatitudeRule,
            adjustments: preferences.adjustments
        )
        todaySchedule = computed.today
        tomorrowSchedule = computed.tomorrow
        nextPrayer = computed.entry
        ramadanState = engine.ramadanCountdown(
            at: now,
            today: computed.today,
            tomorrow: computed.tomorrow
        )
    }

    public func syncAlarms() async {
        await alarmService.syncRollingSchedule(
            engine: engine,
            location: locationService.activeLocation,
            preferences: preferences
        )
    }

    public func persistWidgetSnapshot(completedPrayersToday: [Prayer], fajrStreak: Int) {
        let snapshot = SharedScheduleSnapshot(
            generatedAt: .now,
            schedule: todaySchedule,
            tomorrowFajr: tomorrowSchedule.fajr,
            fajrStreak: fajrStreak,
            completedPrayersToday: completedPrayersToday,
            fajrAlarmArmed: preferences.fajrAlarmEnabled && alarmService.isAuthorized,
            fajrAlarmTime: alarmService.nextArmedFajrTime ?? tomorrowSchedule.fajr,
            ramadanModeEnabled: preferences.ramadanModeEnabled
        )
        SharedScheduleSnapshotStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    public func toggleLiveActivity(fajrStreak: Int) async {
        if liveActivityService.isActive {
            await liveActivityService.endAll()
        } else {
            await liveActivityService.startOrUpdate(
                nextPrayer: nextPrayer,
                today: todaySchedule,
                tomorrow: tomorrowSchedule,
                ramadanState: ramadanState,
                ramadanModeEnabled: preferences.ramadanModeEnabled,
                fajrStreak: fajrStreak,
                fajrAlarmArmed: preferences.fajrAlarmEnabled
            )
        }
    }

    public func refreshLiveActivityIfRunning(fajrStreak: Int) async {
        guard liveActivityService.isActive else { return }
        await liveActivityService.startOrUpdate(
            nextPrayer: nextPrayer,
            today: todaySchedule,
            tomorrow: tomorrowSchedule,
            ramadanState: ramadanState,
            ramadanModeEnabled: preferences.ramadanModeEnabled,
            fajrStreak: fajrStreak,
            fajrAlarmArmed: preferences.fajrAlarmEnabled
        )
    }

    public func openWakeMission(mission: WakeMissionType? = nil) {
        activeMissionType = mission ?? preferences.wakeMission
        showWakeMissionSheet = true
    }

    public func checkPendingMissionTrigger() {
        if SharedAlarmStateStore.pendingMissionTrigger {
            activeMissionType = SharedAlarmStateStore.pendingMissionType
            SharedAlarmStateStore.pendingMissionTrigger = false
            showWakeMissionSheet = true
        }
    }

    public func presentPaywall(headline: String = "Wake up for Fajr. Lock in for Ramadan.") {
        paywallContextHeadline = headline
        showPaywall = true
    }

    public func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == AppConstants.DeepLink.scheme else { return }
        switch url.host?.lowercased() {
        case "wake-mission":
            openWakeMission()
        case "alarm":
            selectedTab = .alarm
        case "clubs":
            selectedTab = .clubs
        default:
            selectedTab = .today
        }
    }

    public func completeWakeMission(modelContext: ModelContext) async {
        alarmService.completeWakeMissionAndCancelFailsafe()

        let todayISO = SharedAlarmStateStore.isoDayString()
        let descriptor = FetchDescriptor<DailyPrayerLog>(
            predicate: #Predicate { $0.dateISO == todayISO }
        )
        let log: DailyPrayerLog
        if let existing = try? modelContext.fetch(descriptor).first {
            log = existing
        } else {
            let created = DailyPrayerLog(dateISO: todayISO, date: .now)
            modelContext.insert(created)
            log = created
        }

        log.fajrCompleted = true
        log.wakeMissionCompleted = true
        log.updatedAt = .now
        try? modelContext.save()

        // Sync today's Fajr check-in into all joined MSA/friend clubs
        for club in clubService.joinedClubs {
            try? await clubService.recordFajrCheckIn(clubID: club.id, localDateISO: todayISO)
        }

        showWakeMissionSheet = false
        HapticEngine.success()
    }
}
