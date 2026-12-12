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

public enum QiblaTabSection: String, CaseIterable, Hashable, Sendable {
    case compass = "Compass"
    case tracker = "30-Day Log"
}

/// Central @MainActor coordinator tying together local astronomy, CoreLocation/Qibla,
/// AlarmKit Silent-Mode scheduling, ActivityKit Live Activities, FamilyControls Focus Shield,
/// local Adhan notifications, StoreKit 2, and MSA Clubs.
@MainActor
@Observable
public final class AppState {
    public let engine = PrayerEngine()
    public let locationService = LocationQiblaService()
    public let alarmService = FajrAlarmService()
    public let notificationService = PrayerNotificationService()
    public let focusShieldService = FocusShieldService()
    public let liveActivityService = LiveActivityService()
    public let subscriptionService = StoreKitSubscriptionService()
    public let clubService = FajrClubService()

    public var preferences: UserPreferences {
        didSet {
            UserPreferencesStore.save(preferences)
            locationService.manualLocationOverride = preferences.manualLocation
            recalculateSchedule()
            syncFocusShield()
        }
    }

    public var selectedTab: MainTab = .today
    public var qiblaSection: QiblaTabSection = .compass
    public var showPaywall: Bool = false
    public var paywallContextHeadline: String = "Protect every Fajr."
    public var showWakeMissionSheet: Bool = false
    public var showFocusShieldSheet: Bool = false
    public var shouldPromptDhikrUnlockOnShieldOpen: Bool = false
    public var activeMissionType: WakeMissionType = .tapAwake
    public private(set) var lastKnownFajrStreak: Int = 0
    public private(set) var storeReviewRequestToken: Int = 0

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
            self?.syncFocusShield()
            Task { @MainActor [weak self] in
                await self?.syncAlarms()
                await self?.syncNotifications()
            }
        }
        self.notificationService.onDeepLinkTapped = { [weak self] url in
            self?.handleDeepLink(url)
        }
        self.subscriptionService.onVerifiedProTransaction = { [weak self] productID, originalID, environment in
            guard let self, let code = self.subscriptionService.appliedAffiliate?.code else { return }
            Task {
                await self.clubService.recordAffiliateAttribution(
                    code: code,
                    productID: productID,
                    originalTransactionID: originalID,
                    environment: environment
                )
            }
        }
    }

    public var streakFreezeActive: Bool {
        subscriptionService.isPro && preferences.streakFreezeEnabled
    }

    public func bootstrap() async {
        recalculateSchedule()
        await subscriptionService.loadProductsAndEntitlements()
        FocusShieldStateStore.cachedIsPro = subscriptionService.isPro
        await clubService.loadJoinedClubs()
        focusShieldService.refreshState()
        if preferences.hasCompletedOnboarding {
            if preferences.manualLocation == nil && locationService.authorizationStatus == .authorizedWhenInUse {
                locationService.requestLocationPermissionAndFix()
            }
            await syncAlarms()
            await syncNotifications()
            syncFocusShield()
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
            preferences: preferences,
            isPro: subscriptionService.isPro
        )
    }

    public func syncNotifications(fajrCompletedToday: Bool = false) async {
        await notificationService.syncPrayerReminders(
            engine: engine,
            location: locationService.activeLocation,
            preferences: preferences,
            fajrCompletedToday: fajrCompletedToday
        )
    }

    public func syncFocusShield() {
        focusShieldService.syncSchedules(
            todaySchedule: todaySchedule,
            tomorrowSchedule: tomorrowSchedule,
            isPro: subscriptionService.isPro,
            excusedPaused: preferences.excusedModeEnabled && preferences.pauseShieldWhenExcused,
            fajrOffsetMinutes: preferences.fajrAlarmOffsetMinutes
        )
    }

    public func persistWidgetSnapshot(completedPrayersToday: [Prayer], fajrStreak: Int) {
        lastKnownFajrStreak = fajrStreak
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
            guard subscriptionService.isPro else {
                presentPaywall(headline: "Unlock Dynamic Island & Ramadan Live Activities")
                return
            }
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

    public func openStreakHistory() {
        qiblaSection = .tracker
        selectedTab = .qibla
    }

    public func openWakeMission(mission: WakeMissionType? = nil) {
        let candidate = mission ?? preferences.wakeMission
        activeMissionType = (candidate.isPro && !subscriptionService.isPro) ? .tapAwake : candidate
        showWakeMissionSheet = true
    }

    public func checkPendingMissionTrigger() {
        guard SharedAlarmStateStore.pendingMissionTrigger else { return }
        guard SharedAlarmStateStore.hasFreshPendingMissionTrigger() else {
            // Auto-expire stale morning triggers so tapping a midday notification never pops Fajr Wake Mission.
            SharedAlarmStateStore.pendingMissionTrigger = false
            return
        }
        activeMissionType = SharedAlarmStateStore.pendingMissionType
        SharedAlarmStateStore.pendingMissionTrigger = false
        showWakeMissionSheet = true
    }

    public func presentPaywall(headline: String = "Protect every Fajr.") {
        paywallContextHeadline = headline
        showPaywall = true
    }

    public func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == AppConstants.DeepLink.scheme else { return }
        switch url.host?.lowercased() {
        case "today":
            selectedTab = .today
        case "wake-mission":
            openWakeMission()
        case "alarm":
            selectedTab = .alarm
        case "clubs":
            selectedTab = .clubs
        case "shield", "shield-unlock":
            focusShieldService.refreshState()
            if url.host?.lowercased() == "shield-unlock",
               focusShieldService.isShieldEngaged,
               focusShieldService.config.dhikrUnlockEnabled,
               !focusShieldService.config.strictPartnerUnlockEnabled {
                shouldPromptDhikrUnlockOnShieldOpen = true
            }
            showFocusShieldSheet = true
        default:
            selectedTab = .today
        }
    }

    public func completeWakeMission(modelContext: ModelContext) async {
        alarmService.completeWakeMissionAndCancelFailsafe()
        notificationService.cancelTodaysFajrLastCall()
        focusShieldService.liftAfterPrayerCheckInIfAllowed()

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
        recordPeakDelightForReview(trigger: .wakeMissionCompleted)
    }

    /// Triggers Apple's native App Store review sheet at genuine peak-delight moments
    /// (first Wake Mission completed or hitting a 3/7/14/30-day Fajr streak), respecting
    /// a strict 90-day cooldown and max 1 prompt per version.
    public func recordPeakDelightForReview(trigger: StoreReviewTrigger, now: Date = .now) {
        guard preferences.hasCompletedOnboarding else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        if StoreReviewPromptPolicy.shouldPrompt(trigger: trigger, currentVersion: version, now: now) {
            StoreReviewPromptPolicy.markPrompted(version: version, at: now)
            storeReviewRequestToken += 1
        }
    }
}

public enum StoreReviewTrigger: Hashable, Sendable {
    case wakeMissionCompleted
    case fajrStreakMilestone(Int)
}

public enum StoreReviewPromptPolicy {
    public static let streakMilestones: Set<Int> = [3, 7, 14, 30]
    public static let cooldownDays: Int = 90

    private static let lastPromptEpochKey = "fajrclub.review.lastPromptEpoch.v1"
    private static let lastPromptVersionKey = "fajrclub.review.lastPromptVersion.v1"

    public static func isEligibleTrigger(_ trigger: StoreReviewTrigger) -> Bool {
        switch trigger {
        case .wakeMissionCompleted:
            return true
        case .fajrStreakMilestone(let days):
            return streakMilestones.contains(days)
        }
    }

    public static func shouldPrompt(
        trigger: StoreReviewTrigger,
        currentVersion: String,
        lastPromptDate: Date?,
        lastPromptVersion: String?,
        now: Date = .now
    ) -> Bool {
        guard isEligibleTrigger(trigger) else { return false }
        if lastPromptVersion == currentVersion {
            return false
        }
        if let lastPromptDate {
            let elapsedDays = now.timeIntervalSince(lastPromptDate) / 86_400
            if elapsedDays < Double(cooldownDays) {
                return false
            }
        }
        return true
    }

    public static func shouldPrompt(
        trigger: StoreReviewTrigger,
        currentVersion: String,
        now: Date = .now
    ) -> Bool {
        let epoch = AppConstants.sharedDefaults.double(forKey: lastPromptEpochKey)
        let lastDate: Date? = epoch > 0 ? Date(timeIntervalSince1970: epoch) : nil
        let lastVersion = AppConstants.sharedDefaults.string(forKey: lastPromptVersionKey)
        return shouldPrompt(
            trigger: trigger,
            currentVersion: currentVersion,
            lastPromptDate: lastDate,
            lastPromptVersion: lastVersion,
            now: now
        )
    }

    public static func markPrompted(version: String, at date: Date = .now) {
        AppConstants.sharedDefaults.set(date.timeIntervalSince1970, forKey: lastPromptEpochKey)
        AppConstants.sharedDefaults.set(version, forKey: lastPromptVersionKey)
    }
}
