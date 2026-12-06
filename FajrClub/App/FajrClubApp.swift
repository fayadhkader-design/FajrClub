import BackgroundTasks
import SwiftData
import SwiftUI

@main
public struct FajrClubApp: App {
    @State private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    public init() {
        registerBackgroundRefresh()
    }

    public var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appState)
                .tint(FajrTheme.accent)
                .task {
                    await appState.bootstrap()
                    scheduleNextBackgroundRefresh()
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
                        scheduleNextBackgroundRefresh()
                    }
                }
        }
        .modelContainer(for: DailyPrayerLog.self)
    }

    private func registerBackgroundRefresh() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: AppConstants.refreshTaskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handleBackgroundRefresh(refreshTask)
        }
    }

    private func handleBackgroundRefresh(_ task: BGAppRefreshTask) {
        scheduleNextBackgroundRefresh()
        let work = Task { @MainActor in
            let prefs = UserPreferencesStore.load()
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

            let notificationService = PrayerNotificationService()
            await notificationService.syncPrayerReminders(
                engine: engine,
                location: location,
                preferences: prefs
            )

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
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
        }
    }

    private func scheduleNextBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: AppConstants.refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }
}
