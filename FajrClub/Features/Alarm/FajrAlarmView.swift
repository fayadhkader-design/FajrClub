import SwiftUI
import UIKit

public struct FajrAlarmView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    private let fajrOffsets = [-30, -15, -10, 0, 10, 15]
    private let suhoorOffsets = [30, 45, 60, 75]

    public init() {}

    private var isPro: Bool {
        appState.subscriptionService.isPro
    }

    public var body: some View {
        @Bindable var bindableState = appState

        Form {
            nextFajrSection
            fajrSetupSection(prefs: $bindableState.preferences)
            nightAndPrayersSection(prefs: $bindableState.preferences)
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Alarm")
        .navigationBarTitleDisplayMode(.large)
        .onDisappear {
            appState.alarmService.stopTonePreview()
        }
    }

    // MARK: - Next Fajr Summary + Quick 5s Test

    private var nextFajrSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Next Fajr")
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.textSecondary)
                        Text(FajrDateFormatting.timeString(appState.alarmService.nextArmedFajrTime ?? appState.tomorrowSchedule.fajr))
                            .font(FajrType.heroTime)
                            .foregroundStyle(FajrTheme.accent)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Sunrise")
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.textSecondary)
                        Text(FajrDateFormatting.timeString(appState.tomorrowSchedule.sunrise))
                            .font(FajrType.metricValue)
                            .foregroundStyle(FajrTheme.textPrimary)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: appState.alarmService.isAuthorized ? "checkmark.circle" : "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(appState.alarmService.isAuthorized ? FajrTheme.sage : FajrTheme.accent)
                    Text(appState.alarmService.lastSyncDescription)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }

                if appState.alarmService.authorizationState == .denied {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Alarm access is turned off in Settings. Enable it so FajrClub can ring through Silent Mode.")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.destructive)

                        Button("Open Settings") {
                            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                                openURL(settingsURL)
                            }
                        }
                        .buttonStyle(FajrPrimaryButtonStyle())
                    }
                    .padding(.top, 2)
                } else if !appState.alarmService.isAuthorized {
                    Button {
                        Task {
                            let ok = await appState.alarmService.requestAuthorization()
                            if ok {
                                await appState.syncAlarms()
                            }
                        }
                    } label: {
                        Text("Allow Silent-Mode Alarms")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())
                    .padding(.top, 2)
                }
            }
            .padding(.vertical, 6)
            .listRowBackground(FajrTheme.surface)

            // Compact inline 5-second test right below status
            Button {
                HapticEngine.medium()
                if appState.alarmService.testAlarmCountdownRemaining != nil {
                    appState.alarmService.cancelFiveSecondTest()
                } else {
                    let effectiveMission: WakeMissionType = (appState.preferences.wakeMission.isPro && !isPro)
                        ? .tapAwake
                        : appState.preferences.wakeMission
                    Task {
                        await appState.alarmService.scheduleFiveSecondTestAlarm(
                            mission: effectiveMission,
                            failsafeEnabled: effectiveMission != .none && appState.preferences.failsafeReRingEnabled && isPro,
                            tone: appState.preferences.alarmTone
                        ) {
                            if effectiveMission != .none {
                                appState.openWakeMission(mission: effectiveMission)
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    if let remaining = appState.alarmService.testAlarmCountdownRemaining {
                        Label("Ringing in \(remaining)s · Tap to Cancel", systemImage: "xmark.circle")
                            .foregroundStyle(FajrTheme.destructive)
                    } else {
                        Label("Test Alarm (5s)", systemImage: "bell")
                            .foregroundStyle(FajrTheme.accent)
                    }
                    Spacer()
                }
            }
            .listRowBackground(FajrTheme.surface)

            if let note = appState.alarmService.lastErrorMessage {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)
                    .listRowBackground(FajrTheme.surface)
            }
        }
    }

    // MARK: - Core Fajr Setup (Calm Top-Level Rows -> Focused Sub-Pages)

    private func fajrSetupSection(prefs: Binding<UserPreferences>) -> some View {
        let nextFajrAlarm = appState.alarmService.nextArmedFajrTime
            ?? appState.tomorrowSchedule.fajr.addingTimeInterval(Double(prefs.fajrAlarmOffsetMinutes.wrappedValue) * 60)
        let idealBedtime = FajrBedtimeCalculator.bedtime(
            forFajrAlarm: nextFajrAlarm,
            cycles: prefs.sleepCycleGoal.wrappedValue
        )
        let activeMission: WakeMissionType = (prefs.wakeMission.wrappedValue.isPro && !isPro)
            ? .tapAwake
            : prefs.wakeMission.wrappedValue

        return Section {
            Toggle(isOn: prefs.fajrAlarmEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fajr Alarm")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("Rings even in Silent Mode and Sleep Focus")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.accent)
            .onChange(of: prefs.fajrAlarmEnabled.wrappedValue) { _, _ in
                Task { await appState.syncAlarms() }
            }
            .listRowBackground(FajrTheme.surface)

            if prefs.fajrAlarmEnabled.wrappedValue {
                Picker("Alarm Offset", selection: prefs.fajrAlarmOffsetMinutes) {
                    ForEach(fajrOffsets, id: \.self) { offset in
                        Text(offsetLabel(offset)).tag(offset)
                    }
                }
                .onChange(of: prefs.fajrAlarmOffsetMinutes.wrappedValue) { _, _ in
                    Task { await appState.syncAlarms() }
                }
                .listRowBackground(FajrTheme.surface)
            }

            NavigationLink {
                WakeMissionSettingsView(prefs: prefs)
            } label: {
                HStack {
                    Label("Wake Mission", systemImage: activeMission.sfSymbol)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(activeMission.displayName)
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)

            NavigationLink {
                AlarmSoundSettingsView(prefs: prefs)
            } label: {
                HStack {
                    Label("Sound", systemImage: "speaker.wave.2")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(prefs.alarmTone.wrappedValue.displayName)
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)

            NavigationLink {
                BedtimeSettingsView(prefs: prefs)
            } label: {
                HStack {
                    Label("Bedtime for Fajr", systemImage: "bed.double")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(FajrDateFormatting.timeString(idealBedtime))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Fajr")
        }
    }

    // MARK: - Night & Other Prayer Alerts

    private func nightAndPrayersSection(prefs: Binding<UserPreferences>) -> some View {
        let notifCount = prefs.prayerReminderNotifications.wrappedValue.count
        return Section {
            Toggle(isOn: Binding(
                get: { prefs.suhoorAlarmEnabled.wrappedValue && isPro },
                set: { newValue in
                    if newValue && !isPro {
                        appState.presentPaywall(headline: "Add Suhoor and Tahajjud alarms.")
                        return
                    }
                    prefs.suhoorAlarmEnabled.wrappedValue = newValue
                    Task { await appState.syncAlarms() }
                }
            )) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Suhoor Alarm")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Pre-Fajr reminder before fasting begins")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    if !isPro {
                        Spacer()
                        FajrQuietBadge("Pro")
                    }
                }
            }
            .tint(FajrTheme.sage)
            .listRowBackground(FajrTheme.surface)

            if prefs.suhoorAlarmEnabled.wrappedValue && isPro {
                Picker("Suhoor Lead Time", selection: prefs.suhoorOffsetMinutesBeforeFajr) {
                    ForEach(suhoorOffsets, id: \.self) { mins in
                        Text("\(mins) min before Fajr").tag(mins)
                    }
                }
                .onChange(of: prefs.suhoorOffsetMinutesBeforeFajr.wrappedValue) { _, _ in
                    Task { await appState.syncAlarms() }
                }
                .listRowBackground(FajrTheme.surface)
            }

            Toggle(isOn: Binding(
                get: { prefs.tahajjudAlarmEnabled.wrappedValue && isPro },
                set: { newValue in
                    if newValue && !isPro {
                        appState.presentPaywall(headline: "Add Suhoor and Tahajjud alarms.")
                        return
                    }
                    prefs.tahajjudAlarmEnabled.wrappedValue = newValue
                    Task { await appState.syncAlarms() }
                }
            )) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tahajjud Alarm")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Last third of the night (\(FajrDateFormatting.timeString(appState.todaySchedule.lastThirdOfNight)))")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    if !isPro {
                        Spacer()
                        FajrQuietBadge("Pro")
                    }
                }
            }
            .tint(FajrTheme.accent)
            .listRowBackground(FajrTheme.surface)

            NavigationLink {
                DailyPrayerAlertsView(prefs: prefs)
            } label: {
                HStack {
                    Label("Other Prayer Alerts", systemImage: "bell.badge")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(notifCount == 0 ? "Off" : "\(notifCount) prayers")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Night & Daily Alerts")
        }
    }

    private func offsetLabel(_ offset: Int) -> String {
        if offset == 0 { return "At Fajr" }
        if offset < 0 { return "\(abs(offset)) min before" }
        return "\(offset) min after"
    }
}

// MARK: - Focused Sub-Page: Wake Mission & Failsafe

private struct WakeMissionSettingsView: View {
    @Environment(AppState.self) private var appState
    @Binding var prefs: UserPreferences
    @State private var showBarcodeRegistrationSheet = false

    private var isPro: Bool { appState.subscriptionService.isPro }

    var body: some View {
        Form {
            Section {
                ForEach(WakeMissionType.allCases) { mission in
                    let selected = (prefs.wakeMission == mission) && (!mission.isPro || isPro)
                    Button {
                        HapticEngine.selection()
                        if mission.isPro && !isPro {
                            appState.presentPaywall(headline: "Unlock \(mission.displayName) wake missions.")
                            return
                        }
                        prefs.wakeMission = mission
                        Task { await appState.syncAlarms() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: mission.sfSymbol)
                                .font(.body)
                                .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.textSecondary)
                                .frame(width: 24)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(mission.displayName)
                                        .font(.body)
                                        .foregroundStyle(FajrTheme.textPrimary)
                                    if mission.isPro && !isPro {
                                        FajrQuietBadge("Pro")
                                    }
                                }
                                Text(mission.subtitle)
                                    .font(.footnote)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }

                            Spacer()

                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(FajrTheme.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(FajrTheme.surface)
                }

                if prefs.wakeMission == .barcodeScan && isPro {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(prefs.registeredBarcodeValue == nil ? "No Barcode Registered" : "Registered Barcode")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(FajrTheme.textPrimary)
                            Text(
                                prefs.registeredBarcodeValue.map { "Ending in ••••\($0.suffix(4))" }
                                    ?? "Bind a specific item by your sink."
                            )
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                        }
                        Spacer()
                        Button(prefs.registeredBarcodeValue == nil ? "Register" : "Change") {
                            showBarcodeRegistrationSheet = true
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.accent)
                    }
                    .listRowBackground(FajrTheme.surface)
                }

                if prefs.wakeMission != .none {
                    Button {
                        HapticEngine.light()
                        let mission = (prefs.wakeMission.isPro && !isPro) ? .tapAwake : prefs.wakeMission
                        appState.openWakeMission(mission: mission)
                    } label: {
                        Label("Preview Wake Mission", systemImage: "eye")
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .listRowBackground(FajrTheme.surface)
                }
            } header: {
                Text("Mission Type")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { prefs.failsafeReRingEnabled && isPro },
                    set: { newValue in
                        if newValue && !isPro {
                            appState.presentPaywall(headline: "Prevent accidental snoozing with 30-second re-ring.")
                            return
                        }
                        prefs.failsafeReRingEnabled = newValue
                        Task { await appState.syncAlarms() }
                    }
                )) {
                    HStack(spacing: 8) {
                        Text("30-Second Re-Ring Failsafe")
                            .foregroundStyle(FajrTheme.textPrimary)
                        if !isPro {
                            Spacer()
                            FajrQuietBadge("Pro")
                        }
                    }
                }
                .tint(FajrTheme.accent)
                .listRowBackground(FajrTheme.surface)

                if SharedAlarmStateStore.activeFailsafeAlarmID != nil {
                    Button("Disarm Active Failsafe", role: .destructive) {
                        appState.alarmService.emergencyDisarmFailsafe()
                    }
                    .listRowBackground(FajrTheme.surface)
                }
            } header: {
                Text("Anti-Snooze")
            } footer: {
                Text("If you stop the alarm from the Lock Screen without finishing your mission, it rings again after 30 seconds (up to 3 times).")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Wake Mission")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showBarcodeRegistrationSheet) {
            NavigationStack {
                ScrollView {
                    BarcodeScannerView(
                        title: "Register Bathroom Item",
                        subtitle: "Scan a toothpaste, soap, or bottle barcode near your sink. At Fajr, scan it to turn off your alarm."
                    ) { code in
                        prefs.registeredBarcodeValue = code
                        showBarcodeRegistrationSheet = false
                    }
                    .padding(20)
                }
                .background(FajrDawnCanvas())
                .navigationTitle("Register Barcode")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showBarcodeRegistrationSheet = false }
                    }
                }
            }
        }
    }
}

// MARK: - Focused Sub-Page: Alarm Sound

private struct AlarmSoundSettingsView: View {
    @Environment(AppState.self) private var appState
    @Binding var prefs: UserPreferences

    var body: some View {
        Form {
            Section {
                ForEach(AlarmTone.allCases) { tone in
                    let selected = prefs.alarmTone == tone
                    let playing = appState.alarmService.previewingTone == tone
                    HStack(spacing: 12) {
                        Button {
                            HapticEngine.selection()
                            prefs.alarmTone = tone
                            Task { await appState.syncAlarms() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selected ? "checkmark" : "")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(FajrTheme.accent)
                                    .frame(width: 18)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tone.displayName)
                                        .font(.body)
                                        .foregroundStyle(FajrTheme.textPrimary)
                                    Text(tone.subtitle)
                                        .font(.footnote)
                                        .foregroundStyle(FajrTheme.textSecondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            HapticEngine.light()
                            appState.alarmService.toggleTonePreview(tone)
                        } label: {
                            Image(systemName: playing ? "stop.circle.fill" : "play.circle")
                                .font(.title3)
                                .foregroundStyle(playing ? FajrTheme.sage : FajrTheme.accent)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(playing ? "Stop preview" : "Preview \(tone.displayName)")
                    }
                    .listRowBackground(FajrTheme.surface)
                }
            } footer: {
                Text("Tap the play icon to preview each dawn chime.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Alarm Sound")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            appState.alarmService.stopTonePreview()
        }
    }
}

// MARK: - Focused Sub-Page: Dynamic Bedtime for Fajr

private struct BedtimeSettingsView: View {
    @Environment(AppState.self) private var appState
    @Binding var prefs: UserPreferences

    private let sleepCycleOptions = [4, 5, 6]

    var body: some View {
        let nextFajrAlarm = appState.alarmService.nextArmedFajrTime
            ?? appState.tomorrowSchedule.fajr.addingTimeInterval(Double(prefs.fajrAlarmOffsetMinutes) * 60)
        let idealBedtime = FajrBedtimeCalculator.bedtime(
            forFajrAlarm: nextFajrAlarm,
            cycles: prefs.sleepCycleGoal
        )

        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Recommended Bedtime")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("For \(FajrDateFormatting.timeString(nextFajrAlarm)) Fajr (+15m wind-down)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                    Text(FajrDateFormatting.timeString(idealBedtime))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.accent)
                }
                .listRowBackground(FajrTheme.surface)

                Picker("Sleep Target", selection: $prefs.sleepCycleGoal) {
                    ForEach(sleepCycleOptions, id: \.self) { cycles in
                        Text(sleepCycleLabel(cycles)).tag(cycles)
                    }
                }
                .onChange(of: prefs.sleepCycleGoal) { _, newValue in
                    appState.focusShieldService.config.sleepCycleTarget = newValue
                    appState.syncFocusShield()
                    Task { await appState.syncNotifications() }
                }
                .listRowBackground(FajrTheme.surface)

                Toggle(isOn: $prefs.bedtimeWindDownReminderEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bedtime Reminder")
                        Text("Gentle alert 15 min before bedtime")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
                .tint(FajrTheme.accent)
                .onChange(of: prefs.bedtimeWindDownReminderEnabled) { _, newValue in
                    Task {
                        if newValue && !appState.notificationService.isAuthorized {
                            _ = await appState.notificationService.requestAuthorization()
                        }
                        await appState.syncNotifications()
                    }
                }
                .listRowBackground(FajrTheme.surface)
            } footer: {
                Text("Adjusts automatically every night as Fajr shifts across the seasons.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Bedtime for Fajr")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sleepCycleLabel(_ cycles: Int) -> String {
        switch cycles {
        case 4: "6 hours (4 cycles)"
        case 6: "9 hours (6 cycles)"
        default: "7.5 hours (5 cycles)"
        }
    }
}

// MARK: - Focused Sub-Page: All 5 Prayer Alerts & Safety Net

private struct DailyPrayerAlertsView: View {
    @Environment(AppState.self) private var appState
    @Binding var prefs: UserPreferences

    private let preAdhanOptions = [0, 10, 15, 20]
    private let lastCallOptions = [0, 15, 20, 30]
    private let nonFajrPrayers: [Prayer] = [.dhuhr, .asr, .maghrib, .isha]

    private var isPro: Bool { appState.subscriptionService.isPro }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Adhan Notifications")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        if !appState.notificationService.isAuthorized {
                            Button("Enable") {
                                Task {
                                    let granted = await appState.notificationService.requestAuthorization()
                                    if granted {
                                        await appState.syncNotifications()
                                    }
                                }
                            }
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.accent)
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(Prayer.allCases) { prayer in
                            let active = prefs.prayerReminderNotifications.contains(prayer)
                            Button {
                                HapticEngine.selection()
                                Task {
                                    if !appState.notificationService.isAuthorized {
                                        _ = await appState.notificationService.requestAuthorization()
                                    }
                                    if active {
                                        prefs.prayerReminderNotifications.remove(prayer)
                                    } else {
                                        prefs.prayerReminderNotifications.insert(prayer)
                                    }
                                    await appState.syncNotifications()
                                }
                            } label: {
                                Text(prayer.displayName)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(active ? Color.white : FajrTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(active ? FajrTheme.sage : FajrTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(FajrTheme.surface)

                Picker("Pre-Prayer Reminder", selection: $prefs.preAdhanLeadMinutes) {
                    ForEach(preAdhanOptions, id: \.self) { mins in
                        Text(mins == 0 ? "Off" : "\(mins) min before").tag(mins)
                    }
                }
                .onChange(of: prefs.preAdhanLeadMinutes) { _, _ in
                    Task { await appState.syncNotifications() }
                }
                .listRowBackground(FajrTheme.surface)

                Picker("Fajr Last Call", selection: $prefs.preSunriseLastCallMinutes) {
                    ForEach(lastCallOptions, id: \.self) { mins in
                        Text(mins == 0 ? "Off" : "\(mins) min before Sunrise").tag(mins)
                    }
                }
                .onChange(of: prefs.preSunriseLastCallMinutes) { _, _ in
                    Task { await appState.syncNotifications() }
                }
                .listRowBackground(FajrTheme.surface)

                Toggle(isOn: $prefs.silentPrayerBanners) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Silent Banners Only")
                        Text("Show alerts without sound during class or work")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
                .tint(FajrTheme.sage)
                .onChange(of: prefs.silentPrayerBanners) { _, _ in
                    Task { await appState.syncNotifications() }
                }
                .listRowBackground(FajrTheme.surface)
            } header: {
                Text("Notifications")
            } footer: {
                Text("Fajr Last Call cancels automatically once you mark Fajr prayed or finish your Wake Mission.")
            }

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Dhuhr through Isha")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        if !isPro {
                            FajrQuietBadge("Pro")
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(nonFajrPrayers) { prayer in
                            let active = isPro && prefs.extraPrayerAlarms.contains(prayer)
                            Button {
                                HapticEngine.selection()
                                if !isPro {
                                    appState.presentPaywall(headline: "Ring through Silent Mode for all 5 prayers.")
                                    return
                                }
                                if active {
                                    prefs.extraPrayerAlarms.remove(prayer)
                                } else {
                                    prefs.extraPrayerAlarms.insert(prayer)
                                }
                                Task { await appState.syncAlarms() }
                            } label: {
                                Text(prayer.displayName)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(active ? FajrTheme.onAccent : FajrTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(active ? FajrTheme.accent : FajrTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(FajrTheme.surface)
            } header: {
                Text("Silent-Mode Alarms")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Prayer Alerts")
        .navigationBarTitleDisplayMode(.inline)
    }
}
