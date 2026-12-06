import FamilyControls
import SwiftUI
import UIKit

/// Full Salah & Pre-Fajr Focus Shield control center powered by Apple's
/// FamilyControls, ManagedSettings, and DeviceActivity frameworks.
public struct FocusShieldView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    @State private var showActivityPicker = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var partnerUnlockInput = ""
    @State private var friendSeedInput = ""
    @State private var showEmergencyConfirm = false

    private let windowDurations = [15, 20, 30, 45]

    public init() {}

    private var shield: FocusShieldService {
        appState.focusShieldService
    }

    private var bedtimeDateBinding: Binding<Date> {
        Binding(
            get: {
                var comps = DateComponents()
                comps.hour = shield.config.bedtimeHour
                comps.minute = shield.config.bedtimeMinute
                return Calendar.current.date(from: comps) ?? .now
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                shield.config.bedtimeHour = comps.hour ?? 23
                shield.config.bedtimeMinute = comps.minute ?? 0
                syncShieldSchedules()
            }
        )
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    statusHeroCard
                    if !appState.notificationService.isAuthorized {
                        notificationGuardrailCard
                    }
                    appSelectionCard
                    bedtimeShieldCard
                    salahWindowsCard
                    accountabilityPartnerCard
                    privacyFooter
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("Salah Focus Shield")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            shield.refreshState()
            draftSelection = shield.selection
            Task { await appState.notificationService.refreshAuthorizationStatus() }
        }
        .familyActivityPicker(
            headerText: appState.subscriptionService.isPro
                ? "Choose any distracting apps or categories to shield before Fajr and during Salah."
                : "Free Forever shields 1 app. Upgrade to Pro for unlimited apps & categories.",
            isPresented: $showActivityPicker,
            selection: $draftSelection
        )
        .onChange(of: showActivityPicker) { _, isPresented in
            if !isPresented {
                let accepted = shield.applySelection(
                    draftSelection,
                    isPro: appState.subscriptionService.isPro
                )
                if accepted {
                    syncShieldSchedules()
                } else {
                    draftSelection = shield.selection
                    appState.presentPaywall(headline: "Shield unlimited distracting apps & categories")
                }
            }
        }
        .alert("Use Daily Emergency Override?", isPresented: $showEmergencyConfirm) {
            Button("Lift Shield Now", role: .destructive) {
                _ = shield.liftShield(useEmergencyOverride: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You get 1 emergency override per day in strict partner mode so you are never locked out.")
        }
    }

    // MARK: - Hero Status & Live Unlock

    private var statusHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                FajrStatusPill(
                    shield.isShieldEngaged
                        ? (shield.activeReason?.shieldTitle ?? "Shield Engaged")
                        : (shield.isAuthorized ? "Screen Time Ready" : "Permission Needed"),
                    systemImage: shield.isShieldEngaged
                        ? "lock.shield.fill"
                        : (shield.isAuthorized ? "checkmark.shield.fill" : "exclamationmark.shield.fill"),
                    tint: shield.isShieldEngaged
                        ? FajrTheme.horizonGold
                        : (shield.isAuthorized ? FajrTheme.emerald : FajrTheme.horizonGoldSoft)
                )
                Spacer()
                Text("\(shield.activeScheduleCount) armed")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            if !shield.isAuthorized {
                Text("Authorize Apple Screen Time (.individual) to shield late-night doomscrolling before Fajr and stay distraction-free during Salah windows.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)

                Button {
                    Task {
                        let ok = await shield.requestAuthorization()
                        if ok {
                            syncShieldSchedules()
                        }
                    }
                } label: {
                    Label("Authorize Screen Time Shield", systemImage: "shield.lefthalf.filled")
                }
                .buttonStyle(FajrPrimaryButtonStyle())
            } else if shield.isShieldEngaged {
                Text("Your chosen apps are currently shielded. Complete your prayer check-in or lift the shield below when ready.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)

                if shield.config.strictPartnerUnlockEnabled {
                    strictUnlockControls
                } else {
                    Button {
                        _ = shield.liftShield()
                    } label: {
                        Label("I'm Ready to Pray — Lift Shield", systemImage: "lock.open.fill")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle(fill: FajrTheme.emeraldGradient, foreground: FajrTheme.obsidian))
                }
            } else {
                Text("Pick apps below and toggle automatic Pre-Fajr Bedtime or Salah Focus Windows — or test shielding right now.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)

                Button {
                    shield.engageManualShield(isPro: appState.subscriptionService.isPro)
                } label: {
                    Label("Engage Focus Shield Now", systemImage: "lock.shield.fill")
                }
                .buttonStyle(FajrPrimaryButtonStyle())
                .disabled(shield.selectionSummary.isEmpty)
                .opacity(shield.selectionSummary.isEmpty ? 0.5 : 1)
            }

            if let msg = shield.statusMessage {
                Text(msg)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FajrTheme.horizonGoldSoft)
            }
        }
        .padding(18)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.35))
    }

    private var strictUnlockControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ACCOUNTABILITY PARTNER UNLOCK CODE")
                .font(.caption2.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)

            HStack(spacing: 10) {
                TextField("4-digit partner code", text: $partnerUnlockInput)
                    .keyboardType(.numberPad)
                    .font(.system(.headline, design: .monospaced, weight: .bold))
                    .padding(12)
                    .background(FajrTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(FajrTheme.textPrimary)

                Button("Unlock") {
                    if shield.liftShield(partnerCodeInput: partnerUnlockInput) {
                        partnerUnlockInput = ""
                    }
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FajrTheme.obsidian)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(FajrTheme.emerald)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if shield.config.canUseEmergencyOverride() {
                Button("Use 1x Daily Emergency Override") {
                    showEmergencyConfirm = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(FajrTheme.coralWarning)
            } else {
                Text("Today's emergency override has been used.")
                    .font(.caption2)
                    .foregroundStyle(FajrTheme.textMuted)
            }
        }
    }

    // MARK: - Notification Guardrail for 2-Tap Shield Unlock

    private var notificationGuardrailCard: some View {
        let isDenied = appState.notificationService.authorizationStatus == .denied
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(FajrTheme.horizonGold)
                Text("Enable Notifications for 2-Tap Unlock")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FajrTheme.textPrimary)
            }

            Text("Apple blocks Screen Time shields from opening apps directly. Allowing notifications lets tapping \"I'm Ready to Pray\" drop an instant banner that jumps right back into FajrClub.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)

            Button {
                if isDenied {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } else {
                    Task {
                        let granted = await appState.notificationService.requestAuthorization()
                        if granted {
                            await appState.syncNotifications()
                        }
                    }
                }
            } label: {
                Label(
                    isDenied ? "Open iOS Settings" : "Enable Unlock Notifications",
                    systemImage: isDenied ? "gearshape.fill" : "bell.fill"
                )
            }
            .buttonStyle(FajrSecondaryButtonStyle())
        }
        .padding(16)
        .fajrCard(accentBorder: FajrTheme.horizonGold.opacity(0.4))
    }

    // MARK: - App & Category Selection

    private var appSelectionCard: some View {
        let summary = shield.selectionSummary
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SHIELDED APPS & CATEGORIES")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
                Spacer()
                Text(appState.subscriptionService.isPro ? "Pro: Unlimited" : "Free: 1 App")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(appState.subscriptionService.isPro ? FajrTheme.emerald : FajrTheme.horizonGold)
            }

            HStack(spacing: 10) {
                countPill(value: summary.applicationCount, label: "Apps", icon: "app.badge.fill")
                countPill(value: summary.categoryCount, label: "Categories", icon: "square.grid.2x2.fill")
                countPill(value: summary.webDomainCount, label: "Sites", icon: "globe")
            }

            Button {
                HapticEngine.light()
                draftSelection = shield.selection
                showActivityPicker = true
            } label: {
                Label(
                    summary.isEmpty ? "Choose Apps to Shield" : "Edit Shielded Apps",
                    systemImage: "hand.raised.app.fill"
                )
            }
            .buttonStyle(FajrSecondaryButtonStyle())
            .disabled(!shield.isAuthorized)
            .opacity(shield.isAuthorized ? 1 : 0.5)
        }
        .padding(16)
        .fajrCard()
    }

    private func countPill(value: Int, label: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Label("\(value)", systemImage: icon)
                .font(.system(.subheadline, design: .monospaced, weight: .bold))
                .foregroundStyle(value > 0 ? FajrTheme.horizonGold : FajrTheme.textSecondary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(FajrTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(FajrTheme.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Pre-Fajr Bedtime Shield

    private var bedtimeShieldCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { shield.config.bedtimeShieldEnabled },
                set: { newValue in
                    shield.config.bedtimeShieldEnabled = newValue
                    syncShieldSchedules()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pre-Fajr Bedtime Shield")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("Shields doomscroll apps from bedtime until Fajr (\(FajrDateFormatting.timeString(appState.tomorrowSchedule.fajr)))")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.horizonGold)

            if shield.config.bedtimeShieldEnabled {
                DatePicker(
                    "Bedtime Lock Starts",
                    selection: bedtimeDateBinding,
                    displayedComponents: .hourAndMinute
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FajrTheme.textPrimary)
            }
        }
        .padding(16)
        .fajrCard()
    }

    // MARK: - Daily Salah Focus Windows

    private var salahWindowsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { shield.config.salahWindowEnabled },
                set: { newValue in
                    shield.config.salahWindowEnabled = newValue
                    syncShieldSchedules()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Salah Focus Windows")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("Auto-shields chosen apps at Adhan until you check off your prayer")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.emerald)

            if shield.config.salahWindowEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    Text("WINDOW DURATION")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.textMuted)

                    HStack(spacing: 8) {
                        ForEach(windowDurations, id: \.self) { mins in
                            let selected = shield.config.salahWindowMinutes == mins
                            Button {
                                HapticEngine.selection()
                                shield.config.salahWindowMinutes = mins
                                syncShieldSchedules()
                            } label: {
                                Text("\(mins) min")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(selected ? FajrTheme.obsidian : FajrTheme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(selected ? FajrTheme.emerald : FajrTheme.surfaceElevated)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("ACTIVE PRAYERS")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.textMuted)

                    HStack(spacing: 6) {
                        ForEach(Prayer.allCases) { prayer in
                            let active = shield.config.shieldedPrayers.contains(prayer)
                            Button {
                                HapticEngine.selection()
                                if active {
                                    shield.config.shieldedPrayers.remove(prayer)
                                } else {
                                    shield.config.shieldedPrayers.insert(prayer)
                                }
                                syncShieldSchedules()
                            } label: {
                                Text(prayer.displayName)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(active ? FajrTheme.obsidian : FajrTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(active ? FajrTheme.horizonGold : FajrTheme.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(16)
        .fajrCard()
    }

    // MARK: - Accountability Partner Strict Unlock (Pro)

    private var accountabilityPartnerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { shield.config.strictPartnerUnlockEnabled },
                set: { newValue in
                    if newValue && !appState.subscriptionService.isPro {
                        appState.presentPaywall(headline: "Unlock Accountability Partner Strict Shield")
                        return
                    }
                    shield.config.strictPartnerUnlockEnabled = newValue
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Accountability Partner Lock")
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
                    Text("Require a rotating 4-digit code from your friend or MSA partner to unlock early (+ 1 daily emergency override).")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.horizonGold)

            if shield.config.strictPartnerUnlockEnabled {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("YOUR PARTNER PAIRING SEED")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FajrTheme.textMuted)
                        Text(shield.config.partnerPairingSeed)
                            .font(.system(.title3, design: .monospaced, weight: .heavy))
                            .foregroundStyle(FajrTheme.horizonGold)
                    }
                    Spacer()
                    ShareLink(
                        item: "Be my FajrClub Accountability Partner! Enter seed \(shield.config.partnerPairingSeed) in FajrClub → Focus Shield → Partner Code Helper whenever I ask for an unlock code."
                    ) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FajrTheme.obsidian)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(FajrTheme.horizonGold)
                            .clipShape(Capsule())
                    }
                    Button {
                        shield.regeneratePartnerSeed()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FajrTheme.textSecondary)
                            .padding(8)
                            .background(FajrTheme.surfaceElevated)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(FajrTheme.border)

            // Partner Helper (generate a rotating 4-digit unlock code for a friend's seed, 100% offline)
            VStack(alignment: .leading, spacing: 8) {
                Text("PARTNER CODE HELPER (FOR A FRIEND)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                HStack(spacing: 10) {
                    TextField("Enter friend's 6-char seed", text: $friendSeedInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced, weight: .bold))
                        .padding(11)
                        .background(FajrTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(FajrTheme.textPrimary)

                    let normalized = AccountabilityCodeGenerator.normalizeSeed(friendSeedInput)
                    if normalized.count == 6 {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text(AccountabilityCodeGenerator.code(forSeed: normalized, at: context.date))
                                .font(.system(.title3, design: .monospaced, weight: .heavy))
                                .foregroundStyle(FajrTheme.emerald)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(FajrTheme.emerald.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(16)
        .fajrCard()
    }

    private var privacyFooter: some View {
        Text("FajrClub uses Apple's opaque ApplicationToken values strictly on-device. Zero app usage data or screen time history ever leaves your iPhone.")
            .font(.caption2)
            .foregroundStyle(FajrTheme.textMuted)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
            .padding(.bottom, 16)
    }

    private func syncShieldSchedules() {
        shield.syncSchedules(
            todaySchedule: appState.todaySchedule,
            tomorrowSchedule: appState.tomorrowSchedule,
            isPro: appState.subscriptionService.isPro
        )
    }
}
