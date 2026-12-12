import StoreKit
import SwiftData
import SwiftUI

public struct RootTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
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
        .onChange(of: appState.storeReviewRequestToken) { _, token in
            guard token > 0 else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                requestReview()
            }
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

/// Editorial 2.0-second "First Light" dawn horizon reveal played once when transitioning
/// from Onboarding into FajrClub's Today tab.
private struct FirstLightEntranceOverlay: View {
    let nextFajrTime: Date
    let onFinished: () -> Void

    @State private var veilOpacity: Double = 0
    @State private var arcProgress: CGFloat = 0
    @State private var horizonProgress: CGFloat = 0.04
    @State private var glowScale: CGFloat = 0.65
    @State private var glowOpacity: Double = 0
    @State private var textOpacity: Double = 0
    @State private var textOffset: CGFloat = 16
    @State private var exitScale: CGFloat = 1.0

    var body: some View {
        ZStack {
            FajrTheme.canvas
                .ignoresSafeArea()

            // Subtle warm first-light glow blooming softly from the horizon
            RadialGradient(
                colors: [
                    FajrTheme.accent.opacity(0.32),
                    FajrTheme.accent.opacity(0.08),
                    Color.clear
                ],
                center: .center,
                startRadius: 8,
                endRadius: 240
            )
            .scaleEffect(x: 1.55 * glowScale, y: 0.72 * glowScale)
            .opacity(glowOpacity)

            VStack(spacing: 22) {
                // Animated mini dawn horizon solar arc drawing gently above Bismillah
                ZStack(alignment: .bottom) {
                    DawnRevealArcShape()
                        .trim(from: 0, to: arcProgress)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    FajrTheme.accent.opacity(0.15),
                                    FajrTheme.accent,
                                    FajrTheme.accent.opacity(0.45)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .frame(width: 164, height: 42)

                    Circle()
                        .fill(FajrTheme.accent)
                        .frame(width: 7, height: 7)
                        .shadow(color: FajrTheme.accent.opacity(0.55), radius: 6)
                        .offset(y: -38 * sin(.pi * min(1, arcProgress)))
                        .offset(x: -82 + 164 * min(1, arcProgress))
                        .opacity(arcProgress > 0.05 ? 1 : 0)
                }
                .frame(width: 164, height: 46)

                VStack(spacing: 7) {
                    Text("Bismillah.")
                        .font(.system(size: 36, weight: .regular, design: .serif))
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
            // Phase 1: Soft veil + dawn horizon blooms smoothly (0.0s -> 1.42s)
            withAnimation(.easeOut(duration: 0.22)) {
                veilOpacity = 1.0
            }
            withAnimation(.easeInOut(duration: 1.15).delay(0.06)) {
                arcProgress = 1.0
            }
            withAnimation(.spring(response: 0.85, dampingFraction: 0.86)) {
                horizonProgress = 1.0
                glowScale = 1.14
                glowOpacity = 1.0
            }
            withAnimation(.easeOut(duration: 0.55).delay(0.18)) {
                textOpacity = 1.0
                textOffset = 0
            }

            try? await Task.sleep(for: .milliseconds(1420))

            // Phase 2: Gentle upward lift & fade into Today (~0.58s, ~2.0s total)
            withAnimation(.easeInOut(duration: 0.56)) {
                veilOpacity = 0.0
                exitScale = 1.045
                textOffset = -12
            }

            try? await Task.sleep(for: .milliseconds(580))
            onFinished()
        }
    }
}

private struct DawnRevealArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.65)
        )
        return path
    }
}
