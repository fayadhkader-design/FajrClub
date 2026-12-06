import SwiftUI
import UIKit

public struct FajrAlarmView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    @State private var showBarcodeRegistrationSheet = false

    private let fajrOffsets = [-30, -15, -10, 0, 10, 15]
    private let suhoorOffsets = [30, 45, 60, 75]
    private let nonFajrPrayers: [Prayer] = [.dhuhr, .asr, .maghrib, .isha]

    public init() {}

    private var isPro: Bool {
        appState.subscriptionService.isPro
    }

    public var body: some View {
        @Bindable var bindableState = appState

        ZStack {
            FajrDawnCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    alarmStatusHero
                    fajrScheduleCard(prefs: $bindableState.preferences)
                    dailyPrayerSchedulesCard(prefs: $bindableState.preferences)
                    alarmToneCard(prefs: $bindableState.preferences)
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
        .onDisappear {
            appState.alarmService.stopTonePreview()
        }
        .sheet(isPresented: $showBarcodeRegistrationSheet) {
            NavigationStack {
                ZStack {
                    FajrDawnCanvas()
                    ScrollView {
                        BarcodeScannerView(
                            title: "Register Bathroom Item Barcode",
                            subtitle: "Scan your toothpaste, hand soap, or bottle barcode once. At Fajr, you will walk to the sink and scan this item to disarm the alarm."
                        ) { code in
                            appState.preferences.registeredBarcodeValue = code
                            showBarcodeRegistrationSheet = false
                        }
                        .padding(20)
                    }
                }
                .navigationTitle("Register Barcode")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showBarcodeRegistrationSheet = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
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
                    HStack(spacing: 6) {
                        Text("Silent-Mode Fajr Alarm")
                            .font(.headline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        badgePill("FREE", tint: FajrTheme.emerald)
                    }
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

            Toggle(isOn: Binding(
                get: { prefs.suhoorAlarmEnabled.wrappedValue && isPro },
                set: { newValue in
                    if newValue && !isPro {
                        appState.presentPaywall(headline: "Unlock Ramadan Suhoor & Tahajjud Alarms")
                        return
                    }
                    prefs.suhoorAlarmEnabled.wrappedValue = newValue
                    Task { await appState.syncAlarms() }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Ramadan Suhoor Alarm")
                            .font(.headline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        if !isPro { badgePill("PRO", tint: FajrTheme.horizonGold) }
                    }
                    Text("Pre-Fajr Silent-Mode reminder to eat Suhoor before fasting begins")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.emerald)

            if prefs.suhoorAlarmEnabled.wrappedValue && isPro {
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

            Divider().overlay(FajrTheme.border)

            Toggle(isOn: Binding(
                get: { prefs.tahajjudAlarmEnabled.wrappedValue && isPro },
                set: { newValue in
                    if newValue && !isPro {
                        appState.presentPaywall(headline: "Unlock Tahajjud Last-Third Night Alarms")
                        return
                    }
                    prefs.tahajjudAlarmEnabled.wrappedValue = newValue
                    Task { await appState.syncAlarms() }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Tahajjud Alarm")
                            .font(.headline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        if !isPro { badgePill("PRO", tint: FajrTheme.horizonGold) }
                    }
                    Text("Last third of the night (\(FajrDateFormatting.timeString(appState.todaySchedule.lastThirdOfNight)))")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.horizonGold)
        }
        .padding(16)
        .fajrCard()
    }

    private func dailyPrayerSchedulesCard(prefs: Binding<UserPreferences>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ALL 5 PRAYER REMINDERS & ALARMS")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
                Spacer()
                if !appState.notificationService.isAuthorized {
                    Button("Enable Alerts") {
                        Task {
                            let granted = await appState.notificationService.requestAuthorization()
                            if granted {
                                await appState.syncNotifications()
                            }
                        }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FajrTheme.emerald)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Gentle Adhan Notifications")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                    badgePill("FREE", tint: FajrTheme.emerald)
                }
                HStack(spacing: 6) {
                    ForEach(Prayer.allCases) { prayer in
                        let active = prefs.prayerReminderNotifications.wrappedValue.contains(prayer)
                        Button {
                            HapticEngine.selection()
                            Task {
                                if !appState.notificationService.isAuthorized {
                                    _ = await appState.notificationService.requestAuthorization()
                                }
                                if active {
                                    prefs.prayerReminderNotifications.wrappedValue.remove(prayer)
                                } else {
                                    prefs.prayerReminderNotifications.wrappedValue.insert(prayer)
                                }
                                await appState.syncNotifications()
                            }
                        } label: {
                            Text(prayer.displayName)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(active ? FajrTheme.obsidian : FajrTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(active ? FajrTheme.emerald : FajrTheme.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider().overlay(FajrTheme.border)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Silent-Mode AlarmKit (Dhuhr – Isha)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                    if !isPro { badgePill("PRO", tint: FajrTheme.horizonGold) }
                }
                HStack(spacing: 8) {
                    ForEach(nonFajrPrayers) { prayer in
                        let active = isPro && prefs.extraPrayerAlarms.wrappedValue.contains(prayer)
                        Button {
                            HapticEngine.selection()
                            if !isPro {
                                appState.presentPaywall(headline: "Unlock Silent-Mode Alarms for All 5 Prayers")
                                return
                            }
                            if active {
                                prefs.extraPrayerAlarms.wrappedValue.remove(prayer)
                            } else {
                                prefs.extraPrayerAlarms.wrappedValue.insert(prayer)
                            }
                            Task { await appState.syncAlarms() }
                        } label: {
                            Text(prayer.displayName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(active ? FajrTheme.obsidian : FajrTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(active ? FajrTheme.horizonGold : FajrTheme.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .fajrCard()
    }

    private func alarmToneCard(prefs: Binding<UserPreferences>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CURATED DAWN ALARM TONE")
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.textMuted)

            ForEach(AlarmTone.allCases) { tone in
                let selected = prefs.alarmTone.wrappedValue == tone
                let playing = appState.alarmService.previewingTone == tone
                HStack(spacing: 12) {
                    Button {
                        HapticEngine.selection()
                        prefs.alarmTone.wrappedValue = tone
                        Task { await appState.syncAlarms() }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? FajrTheme.horizonGold : FajrTheme.textMuted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tone.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text(tone.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)

                    Button {
                        HapticEngine.light()
                        appState.alarmService.toggleTonePreview(tone)
                    } label: {
                        Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill")
                            .font(.title3)
                            .foregroundStyle(playing ? FajrTheme.emerald : FajrTheme.horizonGold)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .fajrCard(elevated: selected, accentBorder: selected ? FajrTheme.horizonGold.opacity(0.55) : nil)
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
                    let mission = (prefs.wakeMission.wrappedValue.isPro && !isPro) ? .tapAwake : prefs.wakeMission.wrappedValue
                    appState.openWakeMission(mission: mission)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)
            }

            ForEach(WakeMissionType.allCases) { mission in
                let effectiveSelected = (prefs.wakeMission.wrappedValue == mission) && (!mission.isPro || isPro)
                Button {
                    HapticEngine.selection()
                    if mission.isPro && !isPro {
                        appState.presentPaywall(headline: "Unlock \(mission.displayName) Wake Mission")
                        return
                    }
                    prefs.wakeMission.wrappedValue = mission
                    Task { await appState.syncAlarms() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: mission.sfSymbol)
                            .font(.title3)
                            .foregroundStyle(effectiveSelected ? FajrTheme.horizonGold : FajrTheme.textSecondary)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(mission.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                if mission.isPro {
                                    badgePill("PRO", tint: FajrTheme.horizonGoldSoft)
                                } else {
                                    badgePill("FREE", tint: FajrTheme.emerald)
                                }
                            }
                            Text(mission.subtitle)
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }

                        Spacer()
                        Image(systemName: effectiveSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(effectiveSelected ? FajrTheme.horizonGold : FajrTheme.textMuted)
                    }
                    .padding(12)
                    .fajrCard(elevated: effectiveSelected, accentBorder: effectiveSelected ? FajrTheme.horizonGold.opacity(0.6) : nil)
                }
                .buttonStyle(.plain)
            }

            if prefs.wakeMission.wrappedValue == .barcodeScan && isPro {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(prefs.registeredBarcodeValue.wrappedValue == nil ? "No Bathroom Barcode Registered" : "Barcode Registered (••••\(prefs.registeredBarcodeValue.wrappedValue!.suffix(4)))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(prefs.registeredBarcodeValue.wrappedValue == nil ? FajrTheme.horizonGoldSoft : FajrTheme.emerald)
                        Text("Optional: bind a specific toothpaste or soap barcode.")
                            .font(.caption2)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                    Button(prefs.registeredBarcodeValue.wrappedValue == nil ? "Register" : "Change") {
                        showBarcodeRegistrationSheet = true
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.obsidian)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(FajrTheme.horizonGold)
                    .clipShape(Capsule())
                }
                .padding(12)
                .fajrCard()
            }
        }
        .padding(16)
        .fajrCard()
    }

    private func failsafeCard(prefs: Binding<UserPreferences>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { prefs.failsafeReRingEnabled.wrappedValue && isPro },
                set: { newValue in
                    if newValue && !isPro {
                        appState.presentPaywall(headline: "Unlock 30-Second Anti-Snooze Failsafe")
                        return
                    }
                    prefs.failsafeReRingEnabled.wrappedValue = newValue
                    Task { await appState.syncAlarms() }
                }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Label("30-Second Re-Ring Failsafe", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.headline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        if !isPro { badgePill("PRO", tint: FajrTheme.horizonGold) }
                    }
                    Text("Because iOS Lock Screen always includes a Stop button, tapping Stop without finishing your Wake Mission triggers an automatic 30s re-ring (up to 3x).")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.horizonGold)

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

            Text("Test your Silent-Mode AlarmKit alert, selected dawn tone, and Wake Mission end-to-end right now without waiting until Fajr.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)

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
                            failsafeEnabled: appState.preferences.failsafeReRingEnabled && isPro,
                            tone: appState.preferences.alarmTone
                        ) {
                            appState.openWakeMission(mission: effectiveMission)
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

    private func badgePill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(FajrTheme.obsidian)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint)
            .clipShape(Capsule())
    }

    private func offsetLabel(_ offset: Int) -> String {
        if offset == 0 { return "At Adhan" }
        if offset < 0 { return "\(abs(offset))m before" }
        return "+\(offset)m after"
    }
}
