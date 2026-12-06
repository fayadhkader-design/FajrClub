import SwiftUI
import UIKit

public struct FajrAlarmView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    private let fajrOffsets = [-30, -15, -10, 0, 10, 15]
    private let suhoorOffsets = [30, 45, 60, 75]

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        ZStack {
            FajrDawnCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    alarmStatusHero
                    fajrScheduleCard(prefs: $bindableState.preferences)
                    wakeMissionPickerCard(prefs: $bindableState.preferences)
                    failsafeCard(prefs: $bindableState.preferences)
                    testAlarmCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("Silent-Mode Alarm")
        .navigationBarTitleDisplayMode(.large)
    }

    private var alarmStatusHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                FajrStatusPill(
                    appState.alarmService.isAuthorized ? "iOS 26 AlarmKit Armed" : "AlarmKit Permission Needed",
                    systemImage: appState.alarmService.isAuthorized ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
                    tint: appState.alarmService.isAuthorized ? FajrTheme.emerald : FajrTheme.horizonGold
                )
                Spacer()
                Text("\(appState.alarmService.scheduledAlarms.count) active")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("NEXT FAJR WAKE-UP")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.textMuted)
                    Text(FajrDateFormatting.timeString(appState.alarmService.nextArmedFajrTime ?? appState.tomorrowSchedule.fajr))
                        .font(.system(size: 36, weight: .bold, design: .monospaced))
                        .foregroundStyle(FajrTheme.horizonGold)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("SUNRISE CUTOFF")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.textMuted)
                    Text(FajrDateFormatting.timeString(appState.tomorrowSchedule.sunrise))
                        .font(.system(.title3, design: .monospaced, weight: .semibold))
                        .foregroundStyle(FajrTheme.textPrimary)
                }
            }

            Text(appState.alarmService.lastSyncDescription)
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)

            if appState.alarmService.authorizationState == .denied {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Alarm permission is turned off in iOS Settings. Enable Alarms for FajrClub to pierce Silent Mode.")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.coralWarning)

                    Button {
                        if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                            openURL(settingsURL)
                        }
                    } label: {
                        Label("Open iOS Settings", systemImage: "gearshape.fill")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())
                }
            } else if !appState.alarmService.isAuthorized {
                Button {
                    Task {
                        let ok = await appState.alarmService.requestAuthorization()
                        if ok {
                            await appState.syncAlarms()
                        }
                    }
                } label: {
                    Label("Authorize AlarmKit Silent-Mode Wake", systemImage: "bell.and.waves.left.and.right.fill")
                }
                .buttonStyle(FajrPrimaryButtonStyle())
            }
        }
        .padding(18)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.35))
    }

    private func fajrScheduleCard(prefs: Binding<UserPreferences>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: prefs.fajrAlarmEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Silent-Mode Fajr Alarm")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("Pierces Silent Mode & Sleep Focus via iOS 26 AlarmKit")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.horizonGold)
            .onChange(of: prefs.fajrAlarmEnabled.wrappedValue) { _, _ in
                Task { await appState.syncAlarms() }
            }

            if prefs.fajrAlarmEnabled.wrappedValue {
                VStack(alignment: .leading, spacing: 8) {
                    Text("OFFSET RELATIVE TO FAJR ADHAN")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.textMuted)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(fajrOffsets, id: \.self) { offset in
                                let selected = prefs.fajrAlarmOffsetMinutes.wrappedValue == offset
                                Button {
                                    HapticEngine.selection()
                                    prefs.fajrAlarmOffsetMinutes.wrappedValue = offset
                                    Task { await appState.syncAlarms() }
                                } label: {
                                    Text(offsetLabel(offset))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(selected ? FajrTheme.obsidian : FajrTheme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(selected ? FajrTheme.horizonGold : FajrTheme.surfaceElevated)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            Divider().overlay(FajrTheme.border)

            Toggle(isOn: prefs.suhoorAlarmEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Ramadan Suhoor Alarm")
                            .font(.headline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        if !appState.subscriptionService.isPro {
                            Text("PRO")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(FajrTheme.obsidian)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(FajrTheme.horizonGold)
                                .clipShape(Capsule())
                        }
                    }
                    Text("Pre-Fajr reminder to eat Suhoor before fasting begins")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.emerald)
            .onChange(of: prefs.suhoorAlarmEnabled.wrappedValue) { _, _ in
                Task { await appState.syncAlarms() }
            }

            if prefs.suhoorAlarmEnabled.wrappedValue {
                Picker("Suhoor Lead Time", selection: prefs.suhoorOffsetMinutesBeforeFajr) {
                    ForEach(suhoorOffsets, id: \.self) { mins in
                        Text("\(mins)m before Fajr").tag(mins)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: prefs.suhoorOffsetMinutesBeforeFajr.wrappedValue) { _, _ in
                    Task { await appState.syncAlarms() }
                }
            }
        }
        .padding(16)
        .fajrCard()
    }

    private func wakeMissionPickerCard(prefs: Binding<UserPreferences>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("WAKE MISSION")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
                Spacer()
                Button("Preview Mission") {
                    HapticEngine.light()
                    appState.openWakeMission(mission: prefs.wakeMission.wrappedValue)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)
            }

            ForEach(WakeMissionType.allCases) { mission in
                let selected = prefs.wakeMission.wrappedValue == mission
                Button {
                    HapticEngine.selection()
                    prefs.wakeMission.wrappedValue = mission
                    Task { await appState.syncAlarms() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: mission.sfSymbol)
                            .font(.title3)
                            .foregroundStyle(selected ? FajrTheme.horizonGold : FajrTheme.textSecondary)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(mission.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                if mission.isPro {
                                    Text("PRO")
                                        .font(.system(size: 9, weight: .heavy))
                                        .foregroundStyle(FajrTheme.obsidian)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(FajrTheme.horizonGoldSoft)
                                        .clipShape(Capsule())
                                } else {
                                    Text("FREE")
                                        .font(.system(size: 9, weight: .heavy))
                                        .foregroundStyle(FajrTheme.obsidian)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(FajrTheme.emerald)
                                        .clipShape(Capsule())
                                }
                            }
                            Text(mission.subtitle)
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }

                        Spacer()
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? FajrTheme.horizonGold : FajrTheme.textMuted)
                    }
                    .padding(12)
                    .fajrCard(elevated: selected, accentBorder: selected ? FajrTheme.horizonGold.opacity(0.6) : nil)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .fajrCard()
    }

    private func failsafeCard(prefs: Binding<UserPreferences>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: prefs.failsafeReRingEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("30-Second Re-Ring Failsafe", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("Because iOS Lock Screen always includes a Stop button, tapping Stop without finishing your Wake Mission triggers an automatic 30s re-ring (up to 3x).")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.horizonGold)
            .onChange(of: prefs.failsafeReRingEnabled.wrappedValue) { _, _ in
                Task { await appState.syncAlarms() }
            }

            if SharedAlarmStateStore.activeFailsafeAlarmID != nil {
                Button("Disarm Active Failsafe") {
                    appState.alarmService.emergencyDisarmFailsafe()
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.coralWarning)
            }
        }
        .padding(16)
        .fajrCard()
    }

    private var testAlarmCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "waveform.path.ecg")
                    .foregroundStyle(FajrTheme.emerald)
                Text("Instant 5-Second Alarm Test")
                    .font(.headline)
                    .foregroundStyle(FajrTheme.textPrimary)
            }

            Text("Test your Silent-Mode AlarmKit alert and Wake Mission end-to-end right now without waiting until Fajr.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)

            Button {
                HapticEngine.medium()
                if appState.alarmService.testAlarmCountdownRemaining != nil {
                    appState.alarmService.cancelFiveSecondTest()
                } else {
                    Task {
                        await appState.alarmService.scheduleFiveSecondTestAlarm(
                            mission: appState.preferences.wakeMission,
                            failsafeEnabled: appState.preferences.failsafeReRingEnabled
                        ) {
                            appState.openWakeMission(mission: appState.preferences.wakeMission)
                        }
                    }
                }
            } label: {
                if let remaining = appState.alarmService.testAlarmCountdownRemaining {
                    Label("Firing in \(remaining)s — Tap to Cancel", systemImage: "xmark.circle.fill")
                } else {
                    Label("Test Alarm in 5 Seconds", systemImage: "play.circle.fill")
                }
            }
            .buttonStyle(FajrPrimaryButtonStyle(fill: FajrTheme.emeraldGradient, foreground: FajrTheme.obsidian))

            if let note = appState.alarmService.lastErrorMessage {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(FajrTheme.horizonGoldSoft)
            }
        }
        .padding(16)
        .fajrCard(elevated: true, accentBorder: FajrTheme.emerald.opacity(0.35))
    }

    private func offsetLabel(_ offset: Int) -> String {
        if offset == 0 { return "At Adhan" }
        if offset < 0 { return "\(abs(offset))m before" }
        return "+\(offset)m after"
    }
}
