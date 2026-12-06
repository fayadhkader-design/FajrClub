import StoreKit
import SwiftData
import SwiftUI

public struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var showAdjustmentsSheet = false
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

        ZStack {
            FajrDawnCanvas()

            Form {
                proStatusSection
                focusShieldSection
                prayerCalculationSection(prefs: $bindableState.preferences)
                locationPrivacySection(prefs: $bindableState.preferences)
                ramadanAndLiveSurfaceSection(prefs: $bindableState.preferences)
                msaAffiliateSection
                accountAndLegalSection
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showAdjustmentsSheet) {
            ManualAdjustmentsSheet(adjustments: $bindableState.preferences.adjustments)
        }
        .sheet(isPresented: $showCitySearchSheet) {
            CitySearchSheet { selected in
                appState.preferences.manualLocation = selected
                if selected == nil {
                    appState.locationService.requestLocationPermissionAndFix()
                }
            }
        }
        .alert("Delete Club Data?", isPresented: $showDeleteClubConfirm) {
            Button("Delete All Club Records", role: .destructive) {
                Task {
                    do {
                        try await appState.clubService.deleteMyClubData()
                        settingsToast = "Your club memberships and check-ins have been deleted."
                    } catch {
                        settingsToast = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes your display name, Fajr streak club memberships, and check-ins from FajrClub.")
        }
        .alert("Reset Local Data?", isPresented: $showResetLocalConfirm) {
            Button("Reset Local Prayer & Alarm Data", role: .destructive) {
                Task { await resetLocalDeviceData() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This erases your on-device prayer & fasting logs, disarms local alarms, and lifts any active Focus Shield. Your App Store subscription is unaffected.")
        }
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        .onAppear {
            displayNameInput = appState.preferences.displayName
            affiliateCodeInput = appState.subscriptionService.appliedAffiliate?.code ?? ""
        }
    }

    private var proStatusSection: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.subscriptionService.isPro ? "FajrClub Pro Active" : "FajrClub Free Forever")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text(appState.subscriptionService.isPro
                         ? "All Wake Missions, Live Activities & unlimited MSA clubs unlocked."
                         : "Upgrade for Pro Wake Missions, Suhoor alarms, Dynamic Island & 20% MSA Iftar share.")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                Spacer()
                if !appState.subscriptionService.isPro {
                    Button("Upgrade") {
                        appState.presentPaywall()
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.obsidian)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(FajrTheme.horizonGold)
                    .clipShape(Capsule())
                }
            }
            .listRowBackground(FajrTheme.surfaceElevated)

            if appState.subscriptionService.isPro {
                Button {
                    showManageSubscriptions = true
                } label: {
                    Label("Manage Subscription", systemImage: "creditcard.fill")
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
                Label("Restore Purchases", systemImage: "arrow.clockwise.circle")
                    .foregroundStyle(FajrTheme.horizonGold)
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Subscription")
        }
    }

    private var focusShieldSection: some View {
        let shield = appState.focusShieldService
        return Section {
            NavigationLink {
                FocusShieldView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: shield.isShieldEngaged ? "lock.shield.fill" : "shield.lefthalf.filled")
                        .font(.title3)
                        .foregroundStyle(shield.isShieldEngaged ? FajrTheme.horizonGold : FajrTheme.emerald)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Salah & Pre-Fajr Focus Shield")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(shield.isShieldEngaged
                             ? "Shield currently engaged"
                             : (shield.activeScheduleCount > 0
                                ? "\(shield.activeScheduleCount) schedule\(shield.activeScheduleCount == 1 ? "" : "s") armed • \(shield.selectionSummary.totalCount) selected"
                                : "Block doomscrolling before Fajr & during Salah (1 app Free)"))
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
            }
            .listRowBackground(FajrTheme.surfaceElevated)
        } header: {
            Text("Screen Time Focus Shield")
        }
    }

    private func prayerCalculationSection(prefs: Binding<UserPreferences>) -> some View {
        Section {
            Picker("Calculation Method", selection: prefs.calculationMethod) {
                ForEach(CalculationMethod.allCases) { method in
                    Text(method.displayName).tag(method)
                }
            }
            .listRowBackground(FajrTheme.surface)

            Picker("Asr Madhhab", selection: prefs.asrMadhhab) {
                ForEach(AsrMadhhab.allCases) { madhhab in
                    Text(madhhab.displayName).tag(madhhab)
                }
            }
            .listRowBackground(FajrTheme.surface)

            Picker("High-Latitude Rule", selection: prefs.highLatitudeRule) {
                ForEach(HighLatitudeRule.allCases) { rule in
                    Text(rule.displayName).tag(rule)
                }
            }
            .listRowBackground(FajrTheme.surface)

            Button {
                showAdjustmentsSheet = true
            } label: {
                HStack {
                    Label("Manual ± Minute Adjustments", systemImage: "slider.horizontal.3")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textMuted)
                }
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Prayer Calculations (100% Local)")
        } footer: {
            Text("Astronomical calculations run strictly offline on your device. Confirm local masjid iqamah times and moon sighting announcements.")
        }
    }

    private func locationPrivacySection(prefs: Binding<UserPreferences>) -> some View {
        Section {
            HStack {
                Label("Active Location", systemImage: "location.fill")
                Spacer()
                Text(appState.locationService.activeLocation.cityName)
                    .foregroundStyle(FajrTheme.horizonGold)
            }
            .listRowBackground(FajrTheme.surface)

            Button {
                showCitySearchSheet = true
            } label: {
                HStack {
                    Label("Search Any City or Use GPS", systemImage: "globe.americas.fill")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textMuted)
                }
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Zero-Tracking Location")
        } footer: {
            Text("GPS coordinates stay strictly in device memory and are never transmitted to any server or third party.")
        }
    }

    private func ramadanAndLiveSurfaceSection(prefs: Binding<UserPreferences>) -> some View {
        Section {
            Toggle(isOn: prefs.ramadanModeEnabled) {
                Label("Ramadan Suhoor / Iftar Banner", systemImage: "moon.haze.fill")
            }
            .tint(FajrTheme.emerald)
            .listRowBackground(FajrTheme.surface)

            Toggle(isOn: Binding(
                get: { prefs.streakFreezeEnabled.wrappedValue && appState.subscriptionService.isPro },
                set: { newValue in
                    if newValue && !appState.subscriptionService.isPro {
                        appState.presentPaywall(headline: "Protect your Fajr streak with Weekly Freeze")
                        return
                    }
                    prefs.streakFreezeEnabled.wrappedValue = newValue
                }
            )) {
                HStack(spacing: 6) {
                    Label("Weekly Streak Freeze", systemImage: "snowflake")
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
            }
            .tint(FajrTheme.horizonGold)
            .listRowBackground(FajrTheme.surface)

            HStack {
                TextField("Your Club Display Name", text: $displayNameInput)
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
                            settingsToast = "Club display name updated to \(clean)."
                        } catch {
                            settingsToast = error.localizedDescription
                        }
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)
            }
            .listRowBackground(FajrTheme.surface)

            Button {
                prefs.hasCompletedOnboarding.wrappedValue = false
            } label: {
                Label("Replay Onboarding Setup", systemImage: "arrow.counterclockwise")
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Display & Onboarding")
        }
    }

    private var msaAffiliateSection: some View {
        Section {
            HStack {
                TextField("MSA / Creator Code (e.g. UNCMSA)", text: $affiliateCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button("Apply") {
                    Task {
                        _ = await appState.subscriptionService.applyAffiliateCode(affiliateCodeInput) { code in
                            await appState.clubService.validateAffiliateCode(code)
                        }
                        settingsToast = appState.subscriptionService.statusMessage
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)
            }
            .listRowBackground(FajrTheme.surface)

            if let partner = appState.subscriptionService.appliedAffiliate {
                HStack {
                    Text("\(partner.partnerName) (\(partner.code))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FajrTheme.emerald)
                    Spacer()
                    Button("Clear") {
                        appState.subscriptionService.clearAffiliateCode()
                        affiliateCodeInput = ""
                    }
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textMuted)
                }
                .listRowBackground(FajrTheme.surface)
            }
        } header: {
            Text("MSA 20% Iftar Partner Code")
        }
    }

    private var accountAndLegalSection: some View {
        Section {
            Link(destination: AppConstants.Legal.privacyPolicyURL) {
                Label("Privacy Policy", systemImage: "hand.raised.fill")
            }
            .listRowBackground(FajrTheme.surface)

            Link(destination: AppConstants.Legal.termsOfUseURL) {
                Label("Terms of Use (EULA)", systemImage: "doc.text.fill")
            }
            .listRowBackground(FajrTheme.surface)

            Link(destination: AppConstants.Legal.supportURL) {
                Label("Support & FAQ", systemImage: "questionmark.circle.fill")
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
                    .font(.caption)
                    .foregroundStyle(FajrTheme.emerald)
                    .listRowBackground(FajrTheme.surface)
            }
        } header: {
            Text("Privacy, Legal & Data Deletion")
        } footer: {
            Text("FajrClub v1.0.0 • Zero ad SDKs • Zero IDFA tracking.")
        }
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
        settingsToast = "Local prayer history, alarms, and Focus Shield settings have been reset."
    }
}

private struct ManualAdjustmentsSheet: View {
    @Binding var adjustments: PrayerAdjustments
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                stepperRow("Fajr", value: $adjustments.fajr)
                stepperRow("Sunrise", value: $adjustments.sunrise)
                stepperRow("Dhuhr", value: $adjustments.dhuhr)
                stepperRow("Asr", value: $adjustments.asr)
                stepperRow("Maghrib", value: $adjustments.maghrib)
                stepperRow("Isha", value: $adjustments.isha)

                Section {
                    Button("Reset All to 0 min") {
                        adjustments = .zero
                    }
                    .foregroundStyle(FajrTheme.horizonGold)
                }
            }
            .navigationTitle("Manual Adjustments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func stepperRow(_ title: String, value: Binding<Int>) -> some View {
        Stepper(value: value, in: -30...30) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue >= 0 ? "+\(value.wrappedValue) min" : "\(value.wrappedValue) min")
                    .font(.system(.subheadline, design: .monospaced, weight: .bold))
                    .foregroundStyle(FajrTheme.horizonGold)
            }
        }
    }
}
