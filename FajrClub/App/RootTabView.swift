import SwiftData
import SwiftUI

public struct RootTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        Group {
            if !appState.preferences.hasCompletedOnboarding {
                OnboardingView()
            } else {
                mainTabView(selection: $bindableState.selectedTab)
            }
        }
        .tint(FajrTheme.horizonGold)
        .fullScreenCover(isPresented: $bindableState.showWakeMissionSheet) {
            WakeMissionSheet(
                mission: appState.activeMissionType,
                registeredBarcode: appState.preferences.registeredBarcodeValue
            ) {
                Task {
                    await appState.completeWakeMission(modelContext: modelContext)
                    syncSnapshot()
                }
            } onEmergencyDismiss: {
                appState.alarmService.emergencyDisarmFailsafe()
                appState.showWakeMissionSheet = false
            }
        }
        .sheet(isPresented: $bindableState.showFocusShieldSheet) {
            NavigationStack {
                FocusShieldView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { appState.showFocusShieldSheet = false }
                        }
                    }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $bindableState.showPaywall) {
            PaywallView(headline: appState.paywallContextHeadline)
        }
        .onChange(of: logs.count) { _, _ in
            syncSnapshot()
        }
        .onChange(of: appState.subscriptionService.isPro) { _, newValue in
            FocusShieldStateStore.cachedIsPro = newValue
            appState.syncFocusShield()
            Task { await appState.syncAlarms() }
        }
        .onAppear {
            syncSnapshot()
        }
    }

    private func mainTabView(selection: Binding<MainTab>) -> some View {
        TabView(selection: selection) {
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
    }

    private func syncSnapshot() {
        let todayISO = SharedAlarmStateStore.isoDayString()
        let todayLog = logs.first { $0.dateISO == todayISO }
        let logsByISO = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        let streak = StreakCalculator.currentFajrStreak(
            logsByISO: logsByISO,
            allowWeeklyFreeze: appState.streakFreezeActive
        )
        appState.persistWidgetSnapshot(
            completedPrayersToday: todayLog?.completedPrayers ?? [],
            fajrStreak: streak
        )
    }
}
