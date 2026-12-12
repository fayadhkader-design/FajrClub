import FamilyControls
import SwiftData
import SwiftUI
import UIKit

/// Native grouped Salah & Pre-Fajr Focus Shield control center.
public struct FocusShieldView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    @State private var showActivityPicker = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var partnerUnlockInput = ""
    @State private var showEmergencyConfirm = false
    @State private var showDhikrUnlockSheet = false
    @State private var freeLimitNotice: String?
    @State private var localPaywallPrompt: FocusPaywallPrompt?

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
        Form {
            statusSection
            if !appState.notificationService.isAuthorized {
                notificationHelperSection
            }
            selectionSection
            schedulesSection
            partnerLockSection
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Focus Shield")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            shield.refreshState()
            draftSelection = shield.selection
            if appState.shouldPromptDhikrUnlockOnShieldOpen && shield.isShieldEngaged && !shield.config.strictPartnerUnlockEnabled {
                appState.shouldPromptDhikrUnlockOnShieldOpen = false
                showDhikrUnlockSheet = true
            }
            Task { await appState.notificationService.refreshAuthorizationStatus() }
        }
        .onChange(of: appState.shouldPromptDhikrUnlockOnShieldOpen) { _, shouldOpen in
            if shouldOpen && shield.isShieldEngaged && !shield.config.strictPartnerUnlockEnabled {
                appState.shouldPromptDhikrUnlockOnShieldOpen = false
                showDhikrUnlockSheet = true
            }
        }
        .familyActivityPicker(
            headerText: appState.subscriptionService.isPro
                ? "Choose apps or categories to pause before Fajr and during Salah."
                : "Free includes 1 individual app. Selecting All Apps, categories, or 2+ apps requires FajrClub Pro.",
            isPresented: $showActivityPicker,
            selection: $draftSelection
        )
        .onChange(of: showActivityPicker) { _, isPresented in
            if !isPresented {
                let attemptedSummary = FocusShieldStateStore.summary(for: draftSelection)
                let accepted = shield.applySelection(
                    draftSelection,
                    isPro: appState.subscriptionService.isPro
                )
                if accepted {
                    freeLimitNotice = nil
                    syncShieldSchedules()
                } else {
                    draftSelection = shield.selection
                    freeLimitNotice = attemptedSummary.proUpgradeReason
                    HapticEngine.warning()
                    let headline = attemptedSummary.proPaywallHeadline
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        localPaywallPrompt = FocusPaywallPrompt(headline: headline)
                    }
                }
            }
        }
        .sheet(item: $localPaywallPrompt) { prompt in
            PaywallView(headline: prompt.headline)
        }
        .sheet(isPresented: $showDhikrUnlockSheet) {
            DhikrShieldUnlockSheet(
                reason: shield.activeReason ?? .manualFocus
            ) { prayedPrayer in
                if let prayer = prayedPrayer {
                    markPrayerCompleted(prayer)
                }
                _ = shield.liftShield()
            }
        }
        .alert("Use Daily Override?", isPresented: $showEmergencyConfirm) {
            Button("Lift Shield", role: .destructive) {
                _ = shield.liftShield(useEmergencyOverride: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You have one override per day in Partner Lock mode so you are never locked out.")
        }
    }

    // MARK: - Status & Primary Action

    private var statusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: shield.isShieldEngaged ? "shield.fill" : "shield")
                        .font(.title3)
                        .foregroundStyle(shield.isShieldEngaged ? FajrTheme.accent : FajrTheme.shieldSlate)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            shield.isShieldEngaged
                                ? (shield.activeReason?.shieldTitle ?? "Focus Shield Active")
                                : (shield.isAuthorized ? "Ready" : "Screen Time Needed")
                        )
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)

                        Text(
                            shield.activeScheduleCount > 0
                                ? "\(shield.activeScheduleCount) automatic \(shield.activeScheduleCount == 1 ? "window" : "windows") scheduled"
                                : "Quiet apps before Fajr and during prayer"
                        )
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                }

                if !shield.isAuthorized {
                    Text("Allow Screen Time access so FajrClub can pause selected apps at bedtime and during prayer times.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)

                    Button("Allow Screen Time") {
                        Task {
                            let ok = await shield.requestAuthorization()
                            if ok {
                                syncShieldSchedules()
                            }
                        }
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())
                } else if shield.isShieldEngaged {
                    Text("Selected apps are paused right now. Lift the shield below whenever you are finished praying.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)

                    if shield.config.strictPartnerUnlockEnabled {
                        strictUnlockControls
                    } else if shield.config.dhikrUnlockEnabled {
                        Button {
                            HapticEngine.light()
                            showDhikrUnlockSheet = true
                        } label: {
                            Label("Pray or Dhikr to Unlock", systemImage: "moon.stars")
                        }
                        .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.sage, foreground: .white))
                    } else {
                        Button("Lift Shield") {
                            _ = shield.liftShield()
                        }
                        .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.sage, foreground: .white))
                    }
                } else {
                    Button("Start Focus Now") {
                        shield.engageManualShield(isPro: appState.subscriptionService.isPro)
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())
                    .disabled(shield.selectionSummary.isEmpty)
                    .opacity(shield.selectionSummary.isEmpty ? 0.45 : 1)
                }

                if let msg = shield.statusMessage {
                    Text(msg)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .padding(.vertical, 6)
            .listRowBackground(FajrTheme.surface)
        }
    }

    private var strictUnlockControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TextField("4-digit partner code", text: $partnerUnlockInput)
                    .keyboardType(.numberPad)
                    .font(FajrType.code)
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(FajrTheme.surfaceElevated)
                    )

                Button("Unlock") {
                    if shield.liftShield(partnerCodeInput: partnerUnlockInput) {
                        partnerUnlockInput = ""
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(FajrTheme.sage)
                )
            }

            if shield.config.canUseEmergencyOverride() {
                Button("Use Daily Override", role: .destructive) {
                    showEmergencyConfirm = true
                }
                .font(.footnote)
            } else {
                Text("Today's override has already been used.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textTertiary)
            }
        }
    }

    // MARK: - Notification Helper

    private var notificationHelperSection: some View {
        let isDenied = appState.notificationService.authorizationStatus == .denied
        return Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Allow notifications to return straight to FajrClub from a paused app.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)

                Button(isDenied ? "Open Settings" : "Allow Notifications") {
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
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(FajrTheme.accent)
            }
            .padding(.vertical, 4)
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Quick Return")
        }
    }

    // MARK: - App Selection

    private var selectionSection: some View {
        let summary = shield.selectionSummary
        return Section {
            HStack {
                Text("Selected")
                    .foregroundStyle(FajrTheme.textPrimary)
                Spacer()
                Text(selectionSummaryText(summary))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(summary.isEmpty ? FajrTheme.textTertiary : FajrTheme.textSecondary)
            }
            .listRowBackground(FajrTheme.surface)

            Button {
                HapticEngine.light()
                freeLimitNotice = nil
                draftSelection = shield.selection
                showActivityPicker = true
            } label: {
                Text(summary.isEmpty ? (appState.subscriptionService.isPro ? "Choose Apps to Pause" : "Pick 1 Free App") : "Edit Selection")
                    .foregroundStyle(FajrTheme.accent)
            }
            .disabled(!shield.isAuthorized)
            .listRowBackground(FajrTheme.surface)

            if let freeLimitNotice, !appState.subscriptionService.isPro {
                VStack(alignment: .leading, spacing: 8) {
                    Text(freeLimitNotice)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Button("Upgrade to Pause All Apps") {
                        HapticEngine.light()
                        localPaywallPrompt = FocusPaywallPrompt(headline: "Pause all apps & categories with Pro.")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FajrTheme.accent)
                }
                .padding(.vertical, 4)
                .listRowBackground(FajrTheme.surface)
            } else if !appState.subscriptionService.isPro {
                Button {
                    HapticEngine.light()
                    localPaywallPrompt = FocusPaywallPrompt(headline: "Pause all apps & categories with Pro.")
                } label: {
                    HStack {
                        Text("Pause All Apps & Categories")
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        FajrQuietBadge("Pro")
                    }
                }
                .listRowBackground(FajrTheme.surface)
            }
        } header: {
            HStack {
                Text("Paused Apps")
                Spacer()
                Text(appState.subscriptionService.isPro ? "Unlimited" : "1 App Free")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textTertiary)
            }
        } footer: {
            if !appState.subscriptionService.isPro {
                Text("Free includes 1 individual app (like TikTok, Instagram, or Discord). Selecting All Apps, a category, or multiple apps unlocks with FajrClub Pro.")
            }
        }
    }

    private func selectionSummaryText(_ summary: FocusShieldSelectionSummary) -> String {
        var parts: [String] = []
        if summary.applicationCount > 0 {
            parts.append("\(summary.applicationCount) \(summary.applicationCount == 1 ? "app" : "apps")")
        }
        if summary.categoryCount > 0 {
            parts.append("\(summary.categoryCount) \(summary.categoryCount == 1 ? "category" : "categories")")
        }
        if summary.webDomainCount > 0 {
            parts.append("\(summary.webDomainCount) \(summary.webDomainCount == 1 ? "site" : "sites")")
        }
        return parts.isEmpty ? "None" : parts.joined(separator: ", ")
    }

    // MARK: - Schedules

    private var schedulesSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { shield.config.bedtimeShieldEnabled },
                set: { newValue in
                    shield.config.bedtimeShieldEnabled = newValue
                    syncShieldSchedules()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pre-Fajr Bedtime")
                    Text("Until Fajr (\(FajrDateFormatting.timeString(appState.tomorrowSchedule.fajr)))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.accent)
            .listRowBackground(FajrTheme.surface)

            if shield.config.bedtimeShieldEnabled {
                Toggle(isOn: Binding(
                    get: { shield.config.syncBedtimeToFajr && appState.subscriptionService.isPro },
                    set: { newValue in
                        if newValue && !appState.subscriptionService.isPro {
                            localPaywallPrompt = FocusPaywallPrompt(headline: "Auto-sync your bedtime shield as Fajr shifts.")
                            return
                        }
                        shield.config.syncBedtimeToFajr = newValue
                        shield.config.sleepCycleTarget = appState.preferences.sleepCycleGoal
                        syncShieldSchedules()
                    }
                )) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sync Bedtime to Fajr")
                            Text("Adjusts automatically as Fajr shifts seasonally")
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                        if !appState.subscriptionService.isPro {
                            Spacer()
                            FajrQuietBadge("Pro")
                        }
                    }
                }
                .tint(FajrTheme.accent)
                .listRowBackground(FajrTheme.surface)

                if shield.config.syncBedtimeToFajr && appState.subscriptionService.isPro {
                    let fajrAlarm = appState.tomorrowSchedule.fajr.addingTimeInterval(Double(appState.preferences.fajrAlarmOffsetMinutes) * 60)
                    let dynamicStart = FajrBedtimeCalculator.bedtime(
                        forFajrAlarm: fajrAlarm,
                        cycles: shield.config.sleepCycleTarget
                    )
                    HStack {
                        Text("Starts Tonight")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        Text(FajrDateFormatting.timeString(dynamicStart))
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .listRowBackground(FajrTheme.surface)
                } else {
                    DatePicker(
                        "Starts At",
                        selection: bedtimeDateBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .listRowBackground(FajrTheme.surface)
                }
            }

            Toggle(isOn: Binding(
                get: { shield.config.salahWindowEnabled },
                set: { newValue in
                    shield.config.salahWindowEnabled = newValue
                    syncShieldSchedules()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Salah Focus Windows")
                    Text("Pauses selected apps at each chosen prayer time")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .tint(FajrTheme.sage)
            .listRowBackground(FajrTheme.surface)

            if shield.config.salahWindowEnabled {
                Picker("Duration", selection: Binding(
                    get: { shield.config.salahWindowMinutes },
                    set: { newValue in
                        shield.config.salahWindowMinutes = newValue
                        syncShieldSchedules()
                    }
                )) {
                    ForEach(windowDurations, id: \.self) { mins in
                        Text("\(mins) minutes").tag(mins)
                    }
                }
                .listRowBackground(FajrTheme.surface)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Prayers")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)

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
            }
        } header: {
            Text("Automatic Schedules")
        }
    }

    // MARK: - Partner Lock (Pushed Sub-Page)

    private var partnerLockSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { shield.config.dhikrUnlockEnabled },
                set: { shield.config.dhikrUnlockEnabled = $0 }
            )) {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pray or Dhikr to Unlock")
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Check off prayer or recite 3 dhikr before reopening paused apps")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                } icon: {
                    Image(systemName: "moon.stars")
                        .foregroundStyle(FajrTheme.accent)
                }
            }
            .tint(FajrTheme.sage)
            .listRowBackground(FajrTheme.surface)

            NavigationLink {
                PartnerLockSettingsView()
            } label: {
                HStack {
                    Label("Accountability Partner", systemImage: "person.2")
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(shield.config.strictPartnerUnlockEnabled ? "On" : "Off")
                        .font(.subheadline)
                        .foregroundStyle(shield.config.strictPartnerUnlockEnabled ? FajrTheme.sage : FajrTheme.textSecondary)
                }
            }
            .listRowBackground(FajrTheme.surface)
        } header: {
            Text("Mindful Unlock & Accountability")
        } footer: {
            Text("Pause mindless reopening with a prayer check-in or 3 short dhikr, or require a friend's rotating code. App selections never leave this iPhone.")
        }
    }

    private func markPrayerCompleted(_ prayer: Prayer) {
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
        log.setCompleted(prayer, true)
        try? modelContext.save()
        if prayer == .fajr {
            appState.notificationService.cancelTodaysFajrLastCall()
        }
    }

    private func syncShieldSchedules() {
        shield.syncSchedules(
            todaySchedule: appState.todaySchedule,
            tomorrowSchedule: appState.tomorrowSchedule,
            isPro: appState.subscriptionService.isPro,
            excusedPaused: appState.preferences.excusedModeEnabled && appState.preferences.pauseShieldWhenExcused,
            fajrOffsetMinutes: appState.preferences.fajrAlarmOffsetMinutes
        )
    }
}

// MARK: - Focused Sub-Page: Accountability Partner Lock

private struct PartnerLockSettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var friendSeedInput = ""
    @State private var localPaywallPrompt: FocusPaywallPrompt?

    private var shield: FocusShieldService {
        appState.focusShieldService
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { shield.config.strictPartnerUnlockEnabled },
                    set: { newValue in
                        if newValue && !appState.subscriptionService.isPro {
                            localPaywallPrompt = FocusPaywallPrompt(headline: "Add an accountability partner lock to Focus Shield.")
                            return
                        }
                        shield.config.strictPartnerUnlockEnabled = newValue
                    }
                )) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Partner Lock")
                            Text("Require a rotating 4-digit friend code to unlock early")
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                        if !appState.subscriptionService.isPro {
                            Spacer()
                            FajrQuietBadge("Pro")
                        }
                    }
                }
                .tint(FajrTheme.accent)
                .listRowBackground(FajrTheme.surface)

                if shield.config.strictPartnerUnlockEnabled {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your Pairing Code")
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                            Text(shield.config.partnerPairingSeed)
                                .font(FajrType.code)
                                .foregroundStyle(FajrTheme.accent)
                        }
                        Spacer()
                        ShareLink(
                            item: "Be my FajrClub accountability partner. Enter code \(shield.config.partnerPairingSeed) in FajrClub Focus Shield whenever I need an unlock code."
                        ) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(FajrTheme.accent)
                        }
                        .padding(.trailing, 8)

                        Button {
                            shield.regeneratePartnerSeed()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Regenerate pairing code")
                    }
                    .listRowBackground(FajrTheme.surface)
                }
            } header: {
                Text("Your Lock")
            } footer: {
                Text("Includes one emergency override per day so you are never locked out.")
            }

            Section {
                HStack(spacing: 12) {
                    TextField("Friend's 6-character code", text: $friendSeedInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(FajrType.code)

                    let normalized = AccountabilityCodeGenerator.normalizeSeed(friendSeedInput)
                    if normalized.count == 6 {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text(AccountabilityCodeGenerator.code(forSeed: normalized, at: context.date))
                                .font(FajrType.code)
                                .foregroundStyle(FajrTheme.sage)
                        }
                    }
                }
                .listRowBackground(FajrTheme.surface)
            } header: {
                Text("Unlock a Friend")
            } footer: {
                Text("Enter a friend's pairing code above to generate their current 4-digit unlock code.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FajrDawnCanvas())
        .navigationTitle("Accountability Partner")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $localPaywallPrompt) { prompt in
            PaywallView(headline: prompt.headline)
        }
    }
}

private struct FocusPaywallPrompt: Identifiable {
    let id = UUID()
    let headline: String
}

// MARK: - Pray or 3-Step Dhikr Mindful Unlock Sheet

public struct DhikrShieldUnlockSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let reason: ShieldReason
    public let onUnlock: (Prayer?) -> Void

    @State private var completedDhikrCount = 0
    @State private var didUnlock = false

    private struct DhikrPrompt {
        let arabic: String
        let transliteration: String
        let meaning: String
    }

    private let prompts: [DhikrPrompt] = [
        DhikrPrompt(arabic: "سُبْحَانَ اللَّهِ", transliteration: "SubhanAllah", meaning: "Glory be to Allah"),
        DhikrPrompt(arabic: "الْحَمْدُ لِلَّهِ", transliteration: "Alhamdulillah", meaning: "All praise is due to Allah"),
        DhikrPrompt(arabic: "اللَّهُ أَكْبَرُ", transliteration: "Allahu Akbar", meaning: "Allah is the Greatest")
    ]

    public init(reason: ShieldReason, onUnlock: @escaping (Prayer?) -> Void) {
        self.reason = reason
        self.onUnlock = onUnlock
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FajrDawnCanvas()

                VStack(spacing: 26) {
                    // Header & Quranic reflection
                    VStack(spacing: 10) {
                        Image(systemName: "moon.stars")
                            .font(.title.weight(.light))
                            .foregroundStyle(FajrTheme.accent)
                            .padding(.top, 10)

                        Text(reason.shieldTitle)
                            .font(FajrType.editorialLarge)
                            .foregroundStyle(FajrTheme.textPrimary)

                        VStack(spacing: 3) {
                            Text("\"Establish prayer for My remembrance.\"")
                                .font(.subheadline.italic())
                                .foregroundStyle(FajrTheme.textSecondary)
                            Text("Quran 20:14")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textTertiary)
                        }
                    }
                    .multilineTextAlignment(.center)

                    // Option 1: Direct Prayer Check-In
                    Button {
                        triggerUnlock(prayedPrayer: reason.associatedPrayer)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline.weight(.semibold))
                            Text(
                                reason.associatedPrayer.map { "I've Prayed \($0.displayName)" }
                                    ?? "I've Finished Praying"
                            )
                        }
                    }
                    .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.sage, foreground: .white))
                    .disabled(didUnlock)

                    // Subtle divider
                    HStack(spacing: 12) {
                        FajrHairline()
                        Text("or recite 3 dhikr to unlock")
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textTertiary)
                            .fixedSize()
                        FajrHairline()
                    }

                    // Option 2: 3-Tap Mindful Dhikr Card
                    VStack(spacing: 20) {
                        HStack(spacing: 8) {
                            ForEach(0..<prompts.count, id: \.self) { index in
                                Capsule(style: .continuous)
                                    .fill(
                                        index < completedDhikrCount
                                            ? FajrTheme.sage
                                            : (index == completedDhikrCount ? FajrTheme.accent : FajrTheme.surfaceElevated)
                                    )
                                    .frame(height: 5)
                                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: completedDhikrCount)
                            }
                        }

                        if didUnlock {
                            VStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.largeTitle)
                                    .foregroundStyle(FajrTheme.sage)
                                Text("Focus Shield Lifted")
                                    .font(.headline)
                                    .foregroundStyle(FajrTheme.sage)
                            }
                            .padding(.vertical, 22)
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        } else {
                            let active = prompts[min(completedDhikrCount, prompts.count - 1)]
                            VStack(spacing: 8) {
                                Text(active.arabic)
                                    .font(.system(size: 32, weight: .regular))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                    .padding(.top, 4)

                                Text(active.transliteration)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(FajrTheme.accent)

                                Text(active.meaning)
                                    .font(.footnote)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                            .id(completedDhikrCount)
                            .transition(.opacity)
                            .padding(.vertical, 6)

                            Button {
                                advanceDhikr()
                            } label: {
                                Text("Tap After Reciting (\(completedDhikrCount + 1) of \(prompts.count))")
                            }
                            .buttonStyle(FajrPrimaryButtonStyle())
                        }
                    }
                    .padding(20)
                    .fajrGroup()

                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Stay Focused") {
                        dismiss()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FajrTheme.textSecondary)
                }
            }
        }
    }

    private func advanceDhikr() {
        HapticEngine.medium()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            completedDhikrCount += 1
        }
        if completedDhikrCount >= prompts.count {
            triggerUnlock(prayedPrayer: nil)
        }
    }

    private func triggerUnlock(prayedPrayer: Prayer?) {
        guard !didUnlock else { return }
        HapticEngine.success()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            didUnlock = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            onUnlock(prayedPrayer)
            dismiss()
        }
    }
}
