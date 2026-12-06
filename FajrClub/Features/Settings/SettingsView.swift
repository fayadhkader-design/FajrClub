import SwiftUI

public struct SettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var showAdjustmentsSheet = false
    @State private var showDeleteClubConfirm = false
    @State private var affiliateCodeInput = ""
    @State private var settingsToast: String?

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        ZStack {
            FajrDawnCanvas()

            Form {
                proStatusSection
                prayerCalculationSection(prefs: $bindableState.preferences)
                locationPrivacySection(prefs: $bindableState.preferences)
                ramadanAndLiveSurfaceSection(prefs: $bindableState.preferences)
                msaAffiliateSection
                v11SalahShieldSection(prefs: $bindableState.preferences)
                accountAndLegalSection
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showAdjustmentsSheet) {
            ManualAdjustmentsSheet(adjustments: $bindableState.preferences.adjustments)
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
        .onAppear {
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

            Menu {
                Button("Use Live On-Device GPS") {
                    prefs.manualLocation.wrappedValue = nil
                    appState.locationService.requestLocationPermissionAndFix()
                }
                Divider()
                ForEach(PrayerLocation.presetCities) { city in
                    Button(city.cityName) {
                        prefs.manualLocation.wrappedValue = city
                    }
                }
            } label: {
                Label("Switch City or Use GPS", systemImage: "globe.americas.fill")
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

    private func v11SalahShieldSection(prefs: Binding<UserPreferences>) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                        .foregroundStyle(FajrTheme.horizonGold)
                    Text("Salah & Pre-Fajr Focus Shield")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    FajrStatusPill("v1.1 Coming", systemImage: "clock.fill", tint: FajrTheme.horizonGold)
                }
                Text("Temporarily shields doomscroll apps from bedtime until Fajr and during 10–20 minute Salah windows using Apple Screen Time (FamilyControls). Shipping as a free v1.1 update before Ramadan 2027 (Feb 8).")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.vertical, 4)
            .listRowBackground(FajrTheme.surfaceElevated)

            Toggle(isOn: prefs.salahShieldWaitlistOptIn) {
                Label("Notify Me When v1.1 Shield Ships", systemImage: "bell.badge")
            }
            .tint(FajrTheme.emerald)
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Roadmap Preview")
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
