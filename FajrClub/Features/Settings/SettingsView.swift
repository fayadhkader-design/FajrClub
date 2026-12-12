import StoreKit
import SwiftData
import SwiftUI

public struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var showCitySearchSheet = false
    @State private var showManageSubscriptions = false
    @State private var showDeleteClubConfirm = false
    @State private var showResetLocalConfirm = false
    @State private var displayNameInput = ""
    @State private var affiliateCodeInput = ""
    @State private var settingsToast: String?

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        Form {
            subscriptionSection
            prayerAndFocusSection(prefs: $bindableState.preferences)
            preferencesSection(prefs: $bindableState.preferences)
            partnerCodeSection
            legalAndDataSection
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showCitySearchSheet) {
            CitySearchSheet { selected in
                appState.preferences.manualLocation = selected
                if selected == nil {
                    appState.locationService.requestLocationPermissionAndFix()
                }
            }
        }
        .alert("Delete Club Data?", isPresented: $showDeleteClubConfirm) {
            Button("Delete Club Data", role: .destructive) {
                Task {
                    do {
                        try await appState.clubService.deleteMyClubData()
                        settingsToast = "Your club memberships and check-ins were deleted."
                    } catch {
                        settingsToast = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes your display name, club memberships, and Fajr check-ins.")
        }
        .alert("Reset Local Data?", isPresented: $showResetLocalConfirm) {
            Button("Reset Local Data", role: .destructive) {
                Task { await resetLocalDeviceData() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This erases your on-device prayer logs, turns off alarms, and lifts any active Focus Shield. Your App Store subscription is unaffected.")
        }
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        .onAppear {
            displayNameInput = appState.preferences.displayName
            affiliateCodeInput = appState.subscriptionService.appliedAffiliate?.code ?? ""
        }
    }

    // MARK: - Subscription

    private var subscriptionSection: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(appState.subscriptionService.isPro ? "FajrClub Pro" : "FajrClub Free")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text(
                        appState.subscriptionService.isPro
                            ? "All wake missions, Focus Shield, Live Activities, and clubs unlocked."
                            : "Unlock wake missions, Suhoor alarms, Live Activities, and unlimited clubs."
                    )
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)
                }

                Spacer()

                if !appState.subscriptionService.isPro {
                    Button("Upgrade") {
                        appState.presentPaywall()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FajrTheme.accent)
                }
            }
            .padding(.vertical, 4)
            .listRowBackground(FajrTheme.surface)

            if appState.subscriptionService.isPro {
                Button {
                    showManageSubscriptions = true
                } label: {
                    Label("Manage Subscription", systemImage: "creditcard")
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                .listRowBackground(FajrTheme.surface)
            }

            Button {
                Task {
                    _ = await appState.subscriptionService.restorePurchases()
                    settingsToast = appState.subscriptionService.statusMessage
                }
            } label: {
                Label("Restore Purchases", systemImage: "arrow.clockwise")
                    .foregroundStyle(FajrTheme.accent)
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Membership")
        }
    }

    // MARK: - Prayer & Focus (Calm Progressive Disclosure)

    private func prayerAndFocusSection(prefs: Binding<UserPreferences>) -> some View {
        let shield = appState.focusShieldService
        return Section {
            NavigationLink {
                FocusShieldView()
            } label: {
                HStack {
                    Label("Focus Shield", systemImage: shield.isShieldEngaged ? "shield.fill" : "shield")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(
                        shield.isShieldEngaged
                            ? "Active"
                            : (shield.activeScheduleCount > 0 ? "\(shield.activeScheduleCount) active" : "Off")
                    )
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(shield.isShieldEngaged ? FajrTheme.accent : FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)

            NavigationLink {
                PrayerCalculationSettingsView(prefs: prefs)
            } label: {
                HStack {
                    Label("Prayer Calculation", systemImage: "clock")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(prefs.calculationMethod.wrappedValue.shortName)
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)

            Button {
                showCitySearchSheet = true
            } label: {
                HStack {
                    Label("Location", systemImage: "location")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(appState.locationService.activeLocation.cityName)
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FajrTheme.textTertiary)
                }
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Prayer & Focus")
        } footer: {
            Text("Prayer times calculate offline on your iPhone. Coordinates never leave this device.")
        }
    }

    // MARK: - Preferences

    private func preferencesSection(prefs: Binding<UserPreferences>) -> some View {
        Section {
            Toggle(isOn: prefs.ramadanModeEnabled) {
                Label("Ramadan Countdown", systemImage: "moon.haze")
            }
            .tint(FajrTheme.sage)
            .listRowBackground(FajrTheme.surface)

            Toggle(isOn: prefs.jumuahReminderEnabled) {
                Label("Friday Surah Al-Kahf Reminder", systemImage: "book.closed")
            }
            .tint(FajrTheme.accent)
            .onChange(of: prefs.jumuahReminderEnabled.wrappedValue) { _, _ in
                Task { await appState.syncNotifications() }
            }
            .listRowBackground(FajrTheme.surface)

            Toggle(isOn: prefs.sunnahFastRemindersEnabled) {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Sunnah Fast Reminders")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Evening nudge before Mondays, Thursdays, and White Days")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                } icon: {
                    Image(systemName: "moon")
                        .foregroundStyle(FajrTheme.accent)
                }
            }
            .tint(FajrTheme.sage)
            .onChange(of: prefs.sunnahFastRemindersEnabled.wrappedValue) { _, newValue in
                Task {
                    if newValue && !appState.notificationService.isAuthorized {
                        _ = await appState.notificationService.requestAuthorization()
                    }
                    await appState.syncNotifications()
                }
            }
            .listRowBackground(FajrTheme.surface)

            Toggle(isOn: prefs.excusedModeEnabled) {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Excused Mode")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Pause streaks for menstruation, travel, or illness")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                } icon: {
                    Image(systemName: "pause.circle")
                        .foregroundStyle(FajrTheme.accent)
                }
            }
            .tint(FajrTheme.shieldSlate)
            .onChange(of: prefs.excusedModeEnabled.wrappedValue) { _, newValue in
                if newValue {
                    markTodayExcusedInSwiftData()
                }
                appState.syncFocusShield()
                Task {
                    await appState.syncAlarms()
                    await appState.syncNotifications()
                }
            }
            .listRowBackground(FajrTheme.surface)

            if prefs.excusedModeEnabled.wrappedValue {
                Toggle("Pause Alarms While Excused", isOn: prefs.pauseAlarmsWhenExcused)
                    .tint(FajrTheme.shieldSlate)
                    .onChange(of: prefs.pauseAlarmsWhenExcused.wrappedValue) { _, _ in
                        Task {
                            await appState.syncAlarms()
                            await appState.syncNotifications()
                        }
                    }
                    .listRowBackground(FajrTheme.surface)

                Toggle("Pause Focus Shield While Excused", isOn: prefs.pauseShieldWhenExcused)
                    .tint(FajrTheme.shieldSlate)
                    .onChange(of: prefs.pauseShieldWhenExcused.wrappedValue) { _, _ in
                        appState.syncFocusShield()
                    }
                    .listRowBackground(FajrTheme.surface)
            }

            Toggle(isOn: Binding(
                get: { prefs.streakFreezeEnabled.wrappedValue && appState.subscriptionService.isPro },
                set: { newValue in
                    if newValue && !appState.subscriptionService.isPro {
                        appState.presentPaywall(headline: "Protect your streak with a weekly freeze.")
                        return
                    }
                    prefs.streakFreezeEnabled.wrappedValue = newValue
                }
            )) {
                Label {
                    HStack(spacing: 8) {
                        Text("Weekly Streak Freeze")
                            .foregroundStyle(FajrTheme.textPrimary)
                        if !appState.subscriptionService.isPro {
                            Spacer()
                            FajrQuietBadge("Pro")
                        }
                    }
                } icon: {
                    Image(systemName: "snowflake")
                        .foregroundStyle(FajrTheme.accent)
                }
            }
            .tint(FajrTheme.accent)
            .listRowBackground(FajrTheme.surface)

            HStack {
                TextField("Club Display Name", text: $displayNameInput)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                Button("Save") {
                    let clean = displayNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !clean.isEmpty else { return }
                    appState.preferences.displayName = clean
                    Task {
                        do {
                            try await appState.clubService.updateDisplayName(clean)
                            HapticEngine.success()
                            settingsToast = "Display name updated to \(clean)."
                        } catch {
                            settingsToast = error.localizedDescription
                        }
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(FajrTheme.accent)
            }
            .listRowBackground(FajrTheme.surface)

            Button {
                prefs.hasCompletedOnboarding.wrappedValue = false
            } label: {
                Label("Replay Setup", systemImage: "arrow.counterclockwise")
                    .foregroundStyle(FajrTheme.textPrimary)
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Routine & Profile")
        }
    }

    // MARK: - Partner & Creator Code

    private var partnerCodeSection: some View {
        Section {
            HStack {
                TextField("MSA or creator code", text: $affiliateCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(FajrType.code)
                Button("Apply") {
                    Task {
                        _ = await appState.subscriptionService.applyAffiliateCode(affiliateCodeInput) { code in
                            await appState.clubService.validateAffiliateCode(code)
                        }
                        settingsToast = appState.subscriptionService.statusMessage
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(FajrTheme.accent)
            }
            .listRowBackground(FajrTheme.surface)

            if let partner = appState.subscriptionService.appliedAffiliate {
                HStack {
                    Text("\(partner.partnerName) (\(partner.code))")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.sage)
                    Spacer()
                    Button("Remove") {
                        appState.subscriptionService.clearAffiliateCode()
                        affiliateCodeInput = ""
                    }
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)
                }
                .listRowBackground(FajrTheme.surface)
            }
        } header: {
            Text("Partner & Creator Code")
        } footer: {
            Text("Attributes 20% of net Pro proceeds to your MSA or creator partner.")
        }
    }

    // MARK: - Legal & Data

    private var legalAndDataSection: some View {
        Section {
            Link(destination: AppConstants.Legal.privacyPolicyURL) {
                Label("Privacy Policy", systemImage: "hand.raised")
            }
            .listRowBackground(FajrTheme.surface)

            Link(destination: AppConstants.Legal.termsOfUseURL) {
                Label("Terms of Use", systemImage: "doc.text")
            }
            .listRowBackground(FajrTheme.surface)

            Link(destination: AppConstants.Legal.supportURL) {
                Label("Support", systemImage: "questionmark.circle")
            }
            .listRowBackground(FajrTheme.surface)

            Button(role: .destructive) {
                showDeleteClubConfirm = true
            } label: {
                Label("Delete Club Data", systemImage: "trash")
            }
            .listRowBackground(FajrTheme.surface)

            Button(role: .destructive) {
                showResetLocalConfirm = true
            } label: {
                Label("Reset Local Data", systemImage: "arrow.counterclockwise.circle")
            }
            .listRowBackground(FajrTheme.surface)

            if let settingsToast {
                Text(settingsToast)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.sage)
                    .listRowBackground(FajrTheme.surface)
            }
        } header: {
            Text("Privacy & Data")
        } footer: {
            Text("FajrClub \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
        }
    }

    private func markTodayExcusedInSwiftData() {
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
        log.isExcused = true
        log.updatedAt = .now
        try? modelContext.save()
    }

    private func resetLocalDeviceData() async {
        try? modelContext.delete(model: DailyPrayerLog.self)
        try? modelContext.save()

        appState.alarmService.emergencyDisarmFailsafe()
        appState.focusShieldService.stopAllMonitoring()
        FocusShieldStateStore.clearShield()
        appState.focusShieldService.refreshState()
        await appState.liveActivityService.endAll()

        var fresh = UserPreferences()
        fresh.hasCompletedOnboarding = true
        fresh.fajrAlarmEnabled = false
        fresh.prayerReminderNotifications = []
        appState.preferences = fresh

        await appState.syncAlarms()
        await appState.syncNotifications()
        appState.persistWidgetSnapshot(completedPrayersToday: [], fajrStreak: 0)
        displayNameInput = ""
        HapticEngine.success()
        settingsToast = "Local prayer logs, alarms, and Focus Shield settings were reset."
    }
}

private struct PrayerCalculationSettingsView: View {
    @Binding var prefs: UserPreferences
    @State private var showAdjustmentsSheet = false

    var body: some View {
        Form {
            Section {
                Picker("Calculation Method", selection: $prefs.calculationMethod) {
                    ForEach(CalculationMethod.allCases) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                .listRowBackground(FajrTheme.surface)

                Picker("Asr Madhhab", selection: $prefs.asrMadhhab) {
                    ForEach(AsrMadhhab.allCases) { madhhab in
                        Text(madhhab.displayName).tag(madhhab)
                    }
                }
                .listRowBackground(FajrTheme.surface)

                Picker("High-Latitude Rule", selection: $prefs.highLatitudeRule) {
                    ForEach(HighLatitudeRule.allCases) { rule in
                        Text(rule.displayName).tag(rule)
                    }
                }
                .listRowBackground(FajrTheme.surface)

                Picker("Hijri Date Offset", selection: $prefs.hijriDayOffset) {
                    ForEach(-2...2, id: \.self) { offset in
                        Text(offset == 0 ? "Standard" : (offset > 0 ? "+\(offset)d" : "\(offset)d")).tag(offset)
                    }
                }
                .listRowBackground(FajrTheme.surface)

                Button {
                    showAdjustmentsSheet = true
                } label: {
                    HStack {
                        Label("Minute Adjustments", systemImage: "slider.horizontal.3")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        Text(adjustmentsSummary(prefs.adjustments))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
                .listRowBackground(FajrTheme.surface)
            } footer: {
                Text("Calculated offline on your iPhone. Confirm local masjid iqamah times.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Prayer Calculation")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAdjustmentsSheet) {
            ManualAdjustmentsSheet(adjustments: $prefs.adjustments)
        }
    }

    private func adjustmentsSummary(_ adj: PrayerAdjustments) -> String {
        let nonZero = [adj.fajr, adj.sunrise, adj.dhuhr, adj.asr, adj.maghrib, adj.isha].filter { $0 != 0 }.count
        return nonZero == 0 ? "None" : "\(nonZero) adjusted"
    }
}

private struct ManualAdjustmentsSheet: View {
    @Binding var adjustments: PrayerAdjustments
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    stepperRow("Fajr", value: $adjustments.fajr)
                    stepperRow("Sunrise", value: $adjustments.sunrise)
                    stepperRow("Dhuhr", value: $adjustments.dhuhr)
                    stepperRow("Asr", value: $adjustments.asr)
                    stepperRow("Maghrib", value: $adjustments.maghrib)
                    stepperRow("Isha", value: $adjustments.isha)
                }

                Section {
                    Button("Reset All to 0 min") {
                        adjustments = .zero
                    }
                    .foregroundStyle(FajrTheme.accent)
                    .listRowBackground(FajrTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FajrDawnCanvas())
            .navigationTitle("Minute Adjustments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func stepperRow(_ title: String, value: Binding<Int>) -> some View {
        Stepper(value: value, in: -30...30) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue >= 0 ? "+\(value.wrappedValue) min" : "\(value.wrappedValue) min")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(value.wrappedValue == 0 ? FajrTheme.textSecondary : FajrTheme.accent)
            }
        }
        .listRowBackground(FajrTheme.surface)
    }
}
