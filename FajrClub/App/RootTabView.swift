import SwiftData
import SwiftUI

public struct RootTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        TabView(selection: $bindableState.selectedTab) {
            Tab("Today", systemImage: "sun.horizon.fill", value: MainTab.today) {
                NavigationStack {
                    TodayView()
                }
            }

            Tab("Fajr Alarm", systemImage: "alarm.waves.left.and.right.fill", value: MainTab.alarm) {
                NavigationStack {
                    FajrAlarmView()
                }
            }

            Tab("Qibla", systemImage: "location.north.circle.fill", value: MainTab.qibla) {
                NavigationStack {
                    QiblaView()
                }
            }

            Tab("Clubs", systemImage: "person.3.fill", value: MainTab.clubs) {
                NavigationStack {
                    ClubView()
                }
            }

            Tab("Settings", systemImage: "gearshape.fill", value: MainTab.settings) {
                NavigationStack {
                    SettingsView()
                }
            }
        }
        .tint(FajrTheme.horizonGold)
        .fullScreenCover(isPresented: Binding(
            get: { !appState.preferences.hasCompletedOnboarding },
            set: { newValue in
                if !newValue {
                    appState.preferences.hasCompletedOnboarding = true
                }
            }
        )) {
            OnboardingView()
        }
        .fullScreenCover(isPresented: $bindableState.showWakeMissionSheet) {
            WakeMissionSheet(mission: appState.activeMissionType) {
                Task {
                    await appState.completeWakeMission(modelContext: modelContext)
                    syncSnapshot()
                }
            } onEmergencyDismiss: {
                appState.alarmService.emergencyDisarmFailsafe()
                appState.showWakeMissionSheet = false
            }
        }
        .sheet(isPresented: $bindableState.showPaywall) {
            PaywallView(headline: appState.paywallContextHeadline)
        }
        .onChange(of: logs.count) { _, _ in
            syncSnapshot()
        }
        .onAppear {
            syncSnapshot()
        }
    }

    private func syncSnapshot() {
        let todayISO = SharedAlarmStateStore.isoDayString()
        let todayLog = logs.first { $0.dateISO == todayISO }
        let logsByISO = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        let streak = StreakCalculator.currentFajrStreak(logsByISO: logsByISO)
        appState.persistWidgetSnapshot(
            completedPrayersToday: todayLog?.completedPrayers ?? [],
            fajrStreak: streak
        )
    }
}
