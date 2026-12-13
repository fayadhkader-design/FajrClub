import BackgroundTasks
import SwiftData
import SwiftUI
import UIKit

/// Ensures a `BGTask` calls `setTaskCompleted(success:)` at most once across normal
/// completion and background-queue expiration handlers, with zero `@MainActor` isolation
/// traps under Swift 6.
public final class BackgroundTaskCompletionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false
    private let onComplete: @Sendable (Bool) -> Void

    public init(onComplete: @escaping @Sendable (Bool) -> Void) {
        self.onComplete = onComplete
    }

    @discardableResult
    public func completeOnce(success: Bool) -> Bool {
        lock.lock()
        guard !completed else {
            lock.unlock()
            return false
        }
        completed = true
        lock.unlock()
        onComplete(success)
        return true
    }
}

/// Minimal abstraction over `BGAppRefreshTask` so background-queue dispatch and
/// expiration handling can be verified directly in Swift 6 unit tests.
public protocol BackgroundRefreshTaskProtocol: AnyObject {
    var expirationHandler: (() -> Void)? { get set }
    func setTaskCompleted(success: Bool)
}

extension BGAppRefreshTask: BackgroundRefreshTaskProtocol {}

/// Non-isolated coordinator for `BGAppRefreshTask` registration, scheduling, and execution.
///
/// Keeping registration plus the `BGTaskScheduler` launch and expiration closures strictly
/// outside `@MainActor` prevents Swift 6 from emitting `_dispatch_assert_queue_fail` crashes
/// when iOS wakes FajrClub on a background GCD queue while the app is closed.
public final class BackgroundRefreshCoordinator: @unchecked Sendable {
    public static let shared = BackgroundRefreshCoordinator()

    private let registrationLock = NSLock()
    private var hasRegistered = false

    private init() {}

    /// Registers the background app refresh launch handler idempotently.
    /// Must be invoked synchronously before `application(_:didFinishLaunchingWithOptions:)` returns.
    public nonisolated func register() {
        registrationLock.lock()
        guard !hasRegistered else {
            registrationLock.unlock()
            return
        }
        hasRegistered = true
        registrationLock.unlock()

        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: AppConstants.refreshTaskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Self.shared.handleBackgroundRefresh(refreshTask)
        }
    }

    public nonisolated func scheduleNextRefresh(after interval: TimeInterval = 6 * 3600) {
        let request = BGAppRefreshTaskRequest(identifier: AppConstants.refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        try? BGTaskScheduler.shared.submit(request)
    }

    public nonisolated func handleBackgroundRefresh(
        _ task: any BackgroundRefreshTaskProtocol,
        scheduleNext: Bool = true,
        workOperation: (@Sendable () async -> Bool)? = nil
    ) {
        if scheduleNext {
            scheduleNextRefresh()
        }

        nonisolated(unsafe) let refreshTask = task
        let gate = BackgroundTaskCompletionGate { success in
            refreshTask.setTaskCompleted(success: success)
        }

        let runWork: @Sendable () async -> Bool = workOperation ?? {
            await Self.performDefaultRefreshWork()
        }

        let work = Task {
            let succeeded = await runWork()
            gate.completeOnce(success: succeeded && !Task.isCancelled)
        }

        refreshTask.expirationHandler = {
            work.cancel()
            gate.completeOnce(success: false)
        }
    }

    @MainActor
    private static func performDefaultRefreshWork() async -> Bool {
        guard !Task.isCancelled else { return false }

        let prefs = UserPreferencesStore.load()
        guard prefs.hasCompletedOnboarding else {
            return true
        }

        let engine = PrayerEngine()
        let isPro = FocusShieldStateStore.cachedIsPro
        let location = prefs.manualLocation
            ?? SharedLastGPSLocationStore.load()
            ?? SharedScheduleSnapshotStore.load()?.schedule.location
            ?? .chapelHill

        let alarmService = FajrAlarmService(observeSystemUpdates: false)
        await alarmService.syncRollingSchedule(
            engine: engine,
            location: location,
            preferences: prefs,
            isPro: isPro
        )
        guard !Task.isCancelled else { return false }

        let notificationService = PrayerNotificationService(registerAsDelegate: false)
        await notificationService.syncPrayerReminders(
            engine: engine,
            location: location,
            preferences: prefs
        )
        guard !Task.isCancelled else { return false }

        let computed = engine.nextPrayer(
            after: .now,
            location: location,
            method: prefs.calculationMethod,
            madhhab: prefs.asrMadhhab,
            highLatitudeRule: prefs.highLatitudeRule,
            adjustments: prefs.adjustments
        )
        let focusShield = FocusShieldService()
        focusShield.syncSchedules(
            todaySchedule: computed.today,
            tomorrowSchedule: computed.tomorrow,
            isPro: isPro,
            excusedPaused: prefs.excusedModeEnabled && prefs.pauseShieldWhenExcused,
            fajrOffsetMinutes: prefs.fajrAlarmOffsetMinutes
        )

        return !Task.isCancelled
    }
}

/// Ensures `UNUserNotificationCenter.current().delegate` and `BGTaskScheduler` handlers
/// are installed synchronously before `didFinishLaunchingWithOptions` returns so cold-launch
/// notification taps and silent background refreshes never drop or crash.
public final class FajrClubAppDelegate: NSObject, UIApplicationDelegate {
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        NotificationCenterDelegateBridge.shared.install()
        BackgroundRefreshCoordinator.shared.register()
        return true
    }
}

@main
public struct FajrClubApp: App {
    @UIApplicationDelegateAdaptor(FajrClubAppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appState)
                .tint(FajrTheme.accent)
                .task {
                    #if DEBUG
                    applyDebugLaunchRouteIfPresent()
                    #endif
                    await appState.bootstrap()
                    #if DEBUG
                    applyPostBootstrapDebugPreviewIfPresent()
                    #endif
                    BackgroundRefreshCoordinator.shared.scheduleNextRefresh()
                }
                .onOpenURL { url in
                    appState.handleDeepLink(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: .fajrClubTriggerWakeMission)) { note in
                    let raw = note.object as? String
                    let mission = raw.flatMap(WakeMissionType.init(rawValue:)) ?? appState.preferences.wakeMission
                    appState.openWakeMission(mission: mission)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        appState.recalculateSchedule()
                        appState.checkPendingMissionTrigger()
                        appState.liveActivityService.syncActiveFlag()
                        appState.focusShieldService.refreshState()
                        Task {
                            await appState.syncAlarms()
                            await appState.syncNotifications()
                            await appState.refreshLiveActivityIfRunning(fajrStreak: appState.lastKnownFajrStreak)
                        }
                    } else if newPhase == .background {
                        BackgroundRefreshCoordinator.shared.scheduleNextRefresh()
                    }
                }
        }
        .modelContainer(for: DailyPrayerLog.self)
    }

    #if DEBUG
    @MainActor
    private func applyDebugLaunchRouteIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-screenshotScreen"), idx + 1 < args.count else { return }
        appState.preferences.hasCompletedOnboarding = true
        let screen = args[idx + 1].lowercased()
        switch screen {
        case "today":
            appState.selectedTab = .today
        case "alarm":
            appState.selectedTab = .alarm
        case "qibla":
            appState.selectedTab = .qibla
        case "clubs", "clubs-demo":
            appState.selectedTab = .clubs
        case "settings":
            appState.selectedTab = .settings
        case "shield":
            appState.selectedTab = .today
            appState.showFocusShieldSheet = true
        case "paywall":
            appState.selectedTab = .today
            appState.presentPaywall(headline: "Protect every Fajr.")
        case "onboarding":
            appState.preferences.hasCompletedOnboarding = false
        default:
            break
        }
    }

    @MainActor
    private func applyPostBootstrapDebugPreviewIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-screenshotScreen"), idx + 1 < args.count else { return }
        if args[idx + 1].lowercased() == "clubs-demo" {
            appState.clubService.seedDebugPreviewClubs()
        }
    }
    #endif
}
