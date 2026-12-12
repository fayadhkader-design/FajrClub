import SwiftData
import SwiftUI

public struct RootTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    @State private var showFirstLightTransition = false

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        ZStack {
            if !appState.preferences.hasCompletedOnboarding {
                OnboardingView()
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 1.03))
                    )
                    .zIndex(1)
            } else {
                mainTabView(selection: $bindableState.selectedTab)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.965))
                    )
                    .zIndex(0)
            }

            if showFirstLightTransition {
                FirstLightEntranceOverlay(
                    nextFajrTime: appState.alarmService.nextArmedFajrTime ?? appState.tomorrowSchedule.fajr
                ) {
                    showFirstLightTransition = false
                }
                .zIndex(2)
                .allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.62, dampingFraction: 0.9), value: appState.preferences.hasCompletedOnboarding)
        .onChange(of: appState.preferences.hasCompletedOnboarding) { oldValue, newValue in
            if !oldValue && newValue && !reduceMotion {
                showFirstLightTransition = true
            }
        }
        .tint(FajrTheme.accent)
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
            Tab("Today", systemImage: "sunrise", value: MainTab.today) {
                NavigationStack {
                    TodayView()
                }
            }

            Tab("Alarm", systemImage: "alarm", value: MainTab.alarm) {
                NavigationStack {
                    FajrAlarmView()
                }
            }

            Tab("Qibla", systemImage: "safari", value: MainTab.qibla) {
                NavigationStack {
                    QiblaView()
                }
            }

            Tab("Clubs", systemImage: "person.2", value: MainTab.clubs) {
                NavigationStack {
                    ClubView()
                }
            }

            Tab("Settings", systemImage: "gearshape", value: MainTab.settings) {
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

/// Editorial "First Light" dawn horizon reveal played once when transitioning
/// from Onboarding into FajrClub's Today tab.
private struct FirstLightEntranceOverlay: View {
    let nextFajrTime: Date
    let onFinished: () -> Void

    @State private var veilOpacity: Double = 0
    @State private var horizonProgress: CGFloat = 0.04
    @State private var glowScale: CGFloat = 0.72
    @State private var glowOpacity: Double = 0
    @State private var textOpacity: Double = 0
    @State private var textOffset: CGFloat = 14
    @State private var exitScale: CGFloat = 1.0

    var body: some View {
        ZStack {
            FajrTheme.canvas
                .ignoresSafeArea()

            // Subtle warm first-light glow blooming softly from the horizon line
            RadialGradient(
                colors: [
                    FajrTheme.accent.opacity(0.28),
                    FajrTheme.accent.opacity(0.06),
                    Color.clear
                ],
                center: .center,
                startRadius: 6,
                endRadius: 210
            )
            .scaleEffect(x: 1.5 * glowScale, y: 0.65 * glowScale)
            .opacity(glowOpacity)

            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text("Bismillah.")
                        .font(.system(size: 34, weight: .regular, design: .serif))
                        .foregroundStyle(FajrTheme.textPrimary)

                    Text("Fajr · \(FajrDateFormatting.timeString(nextFajrTime))")
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(FajrTheme.accent)
                }
                .opacity(textOpacity)
                .offset(y: textOffset)

                // Architectural copper horizon rule drawing outward from center
                GeometryReader { geo in
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    FajrTheme.accent.opacity(0.0),
                                    FajrTheme.accent,
                                    FajrTheme.accent.opacity(0.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geo.size.width * horizonProgress), height: 1.5)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(height: 2)
                .padding(.horizontal, 44)
            }
        }
        .scaleEffect(exitScale)
        .opacity(veilOpacity)
        .task {
            withAnimation(.easeOut(duration: 0.16)) {
                veilOpacity = 1.0
            }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) {
                horizonProgress = 1.0
                glowScale = 1.08
                glowOpacity = 1.0
            }
            withAnimation(.easeOut(duration: 0.38).delay(0.08)) {
                textOpacity = 1.0
                textOffset = 0
            }

            try? await Task.sleep(for: .milliseconds(760))

            withAnimation(.easeInOut(duration: 0.42)) {
                veilOpacity = 0.0
                exitScale = 1.04
                textOffset = -10
            }

            try? await Task.sleep(for: .milliseconds(440))
            onFinished()
        }
    }
}
