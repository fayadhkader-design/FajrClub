import SwiftUI

public struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var currentStep = 0
    @State private var displayName = ""
    @State private var selectedGoal = "Wake up on Silent Mode every Fajr"
    @State private var msaCodeInput = ""
    @State private var codeStatusText: String?
    @State private var showCitySearchSheet = false

    private let wakeGoals = [
        "Wake up on Silent Mode every Fajr",
        "Lock in a 30-day Ramadan 2027 streak",
        "Stop snoozing past Sunrise",
        "Build a 5 AM MSA accountability habit"
    ]

    public init() {}

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            VStack(spacing: 0) {
                progressHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 14)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        switch currentStep {
                        case 0: stepOneGoal
                        case 1: stepTwoCalculation
                        case 2: stepThreePermissions
                        default: stepFourDayZeroPreview
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                }

                footerControls
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .padding(.top, 10)
                    .background(FajrTheme.obsidian.opacity(0.92))
            }
        }
        .onAppear {
            displayName = appState.preferences.displayName
            selectedGoal = appState.preferences.wakeGoalDescription
        }
        .sheet(isPresented: $showCitySearchSheet) {
            CitySearchSheet { selected in
                appState.preferences.manualLocation = selected
                if selected == nil {
                    appState.locationService.requestLocationPermissionAndFix()
                }
            }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "moon.stars.fill")
                        .foregroundStyle(FajrTheme.horizonGold)
                    Text("FajrClub")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                Spacer()
                Text("Step \(currentStep + 1) of 4")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(index <= currentStep ? FajrTheme.horizonGold : FajrTheme.borderStrong)
                        .frame(height: 4)
                }
            }
        }
    }

    // MARK: - Step 1: Fajr Wake Goal

    private var stepOneGoal: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                FajrStatusPill("Zero Ads • Zero Tracking", systemImage: "lock.shield.fill", tint: FajrTheme.emerald)

                Text("Wake up for Fajr — even on Silent Mode.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Built for iOS 26 AlarmKit so your phone wakes you reliably without selling your location or cluttering prayer times with ads.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR FIRST NAME (FOR MSA CLUBS)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                TextField("e.g. Amina", text: $displayName)
                    .textInputAutocapitalization(.words)
                    .padding(14)
                    .background(FajrTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(FajrTheme.borderStrong, lineWidth: 1)
                    )
                    .foregroundStyle(FajrTheme.textPrimary)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("WHAT IS YOUR FAJR GOAL?")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                ForEach(wakeGoals, id: \.self) { goal in
                    let isSelected = selectedGoal == goal
                    Button {
                        HapticEngine.selection()
                        selectedGoal = goal
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? FajrTheme.horizonGold : FajrTheme.textMuted)
                                .font(.title3)
                            Text(goal)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FajrTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .padding(14)
                        .fajrCard(
                            elevated: isSelected,
                            accentBorder: isSelected ? FajrTheme.horizonGold.opacity(0.65) : nil
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Step 2: Calculation Method & Madhhab

    private var stepTwoCalculation: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Calculation Method")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("All solar angles are computed 100% locally on your iPhone. Switch anytime in Settings.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Live preview of today's Fajr & Maghrib
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("FAJR PREVIEW")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.horizonGold)
                    Text(FajrDateFormatting.timeString(appState.todaySchedule.fajr))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("MAGHRIB PREVIEW")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FajrTheme.emerald)
                    Text(FajrDateFormatting.timeString(appState.todaySchedule.maghrib))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                }
            }
            .padding(16)
            .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.35))

            VStack(spacing: 10) {
                ForEach(CalculationMethod.allCases) { method in
                    let selected = appState.preferences.calculationMethod == method
                    Button {
                        HapticEngine.selection()
                        appState.preferences.calculationMethod = method
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(method.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text(method.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? FajrTheme.horizonGold : FajrTheme.textMuted)
                        }
                        .padding(14)
                        .fajrCard(elevated: selected, accentBorder: selected ? FajrTheme.horizonGold.opacity(0.6) : nil)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("ASR MADHHAB")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                Picker("Asr Madhhab", selection: Binding(
                    get: { appState.preferences.asrMadhhab },
                    set: { appState.preferences.asrMadhhab = $0 }
                )) {
                    ForEach(AsrMadhhab.allCases) { madhhab in
                        Text(madhhab.displayName).tag(madhhab)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    // MARK: - Step 3: Location Privacy, AlarmKit & Optional MSA Code

    private var stepThreePermissions: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Permissions & Privacy")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("FajrClub keeps GPS strictly in device memory and uses native iOS 26 AlarmKit for Silent-Mode Fajr reliability.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Location Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "location.fill")
                        .foregroundStyle(FajrTheme.emerald)
                    Text("On-Device Prayer Location")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(appState.locationService.activeLocation.cityName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FajrTheme.horizonGold)
                }

                Text("Coordinates compute Fajr & Qibla in RAM only — 0 bytes ever leave your iPhone.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        HapticEngine.light()
                        appState.preferences.manualLocation = nil
                        appState.locationService.requestLocationPermissionAndFix()
                    } label: {
                        Label("Use On-Device GPS", systemImage: "location.viewfinder")
                    }
                    .buttonStyle(FajrSecondaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        showCitySearchSheet = true
                    } label: {
                        Text("Search City")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FajrTheme.horizonGold)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .background(FajrTheme.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .padding(16)
            .fajrCard()

            // AlarmKit Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "alarm.waves.left.and.right.fill")
                        .foregroundStyle(FajrTheme.horizonGold)
                    Text("Silent-Mode AlarmKit Access")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    if appState.alarmService.isAuthorized {
                        FajrStatusPill("Authorized", systemImage: "checkmark.seal.fill", tint: FajrTheme.emerald)
                    }
                }

                Text("Required for Fajr and Suhoor alarms to ring clearly when Silent Mode or Sleep Focus is active.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)

                Button {
                    Task {
                        let granted = await appState.alarmService.requestAuthorization()
                        if granted {
                            await appState.syncAlarms()
                        }
                    }
                } label: {
                    Label(
                        appState.alarmService.isAuthorized ? "AlarmKit Enabled" : "Enable Silent-Mode Alarms",
                        systemImage: appState.alarmService.isAuthorized ? "checkmark.circle.fill" : "bell.badge.fill"
                    )
                }
                .buttonStyle(FajrPrimaryButtonStyle())
            }
            .padding(16)
            .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.35))

            // Optional MSA Partner Code
            VStack(alignment: .leading, spacing: 10) {
                Text("MSA OR CREATOR CODE (OPTIONAL)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                HStack(spacing: 10) {
                    TextField("e.g. UNCMSA or NCSU27", text: $msaCodeInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(FajrTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(FajrTheme.textPrimary)

                    Button("Apply") {
                        Task {
                            let ok = await appState.subscriptionService.applyAffiliateCode(msaCodeInput) { code in
                                await appState.clubService.validateAffiliateCode(code)
                            }
                            codeStatusText = appState.subscriptionService.statusMessage
                            if ok {
                                msaCodeInput = appState.subscriptionService.appliedAffiliate?.code ?? msaCodeInput
                            }
                        }
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FajrTheme.obsidian)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(FajrTheme.horizonGold)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if let codeStatusText {
                    Text(codeStatusText)
                        .font(.caption)
                        .foregroundStyle(FajrTheme.emerald)
                } else {
                    Text("Attributes your Pro subscription so 20% of net proceeds are donated directly to your MSA's Ramadan Iftar fund.")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .padding(16)
            .fajrCard()
        }
    }

    // MARK: - Step 4: Day-0 Schedule & 5s Test Preview

    private var stepFourDayZeroPreview: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                FajrStatusPill("Ready for Fajr", systemImage: "sparkles", tint: FajrTheme.horizonGold)
                Text("Your Day-0 Schedule")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(FajrTheme.textPrimary)
                Text("\(appState.todaySchedule.location.cityName) • \(appState.todaySchedule.method.shortName) • \(appState.todaySchedule.madhhab.shortName)")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            VStack(spacing: 10) {
                ForEach(appState.todaySchedule.entries) { entry in
                    HStack {
                        Image(systemName: entry.prayer.sfSymbol)
                            .foregroundStyle(entry.prayer == .fajr ? FajrTheme.horizonGold : FajrTheme.textSecondary)
                            .frame(width: 24)
                        Text(entry.prayer.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        Text(FajrDateFormatting.timeString(entry.time))
                            .font(.system(.subheadline, design: .monospaced, weight: .bold))
                            .foregroundStyle(entry.prayer == .fajr ? FajrTheme.horizonGold : FajrTheme.textPrimary)
                    }
                    .padding(.vertical, 6)
                    if entry.prayer != .isha {
                        Divider().overlay(FajrTheme.border)
                    }
                }
            }
            .padding(16)
            .fajrCard(elevated: true)

            // Instant 5-Second Test Preview
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "bolt.shield.fill")
                        .foregroundStyle(FajrTheme.emerald)
                    Text("Verify Silent-Mode Wake Now")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                Text("Run a 5-second AlarmKit test and preview your Wake Mission before tomorrow's Fajr.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)

                Button {
                    let effectiveMission: WakeMissionType = (appState.preferences.wakeMission.isPro && !appState.subscriptionService.isPro)
                        ? .tapAwake
                        : appState.preferences.wakeMission
                    Task {
                        await appState.alarmService.scheduleFiveSecondTestAlarm(
                            mission: effectiveMission,
                            failsafeEnabled: appState.preferences.failsafeReRingEnabled && appState.subscriptionService.isPro,
                            tone: appState.preferences.alarmTone
                        ) {
                            appState.openWakeMission(mission: effectiveMission)
                        }
                    }
                } label: {
                    if let remaining = appState.alarmService.testAlarmCountdownRemaining {
                        Label("Ringing in \(remaining)s...", systemImage: "timer")
                    } else {
                        Label("Test Alarm in 5 Seconds", systemImage: "play.fill")
                    }
                }
                .buttonStyle(FajrSecondaryButtonStyle())
            }
            .padding(16)
            .fajrCard(accentBorder: FajrTheme.emerald.opacity(0.35))
        }
    }

    private var footerControls: some View {
        VStack(spacing: 10) {
            if currentStep < 3 {
                Button {
                    HapticEngine.light()
                    if currentStep == 0 {
                        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            appState.preferences.displayName = trimmed
                        }
                        appState.preferences.wakeGoalDescription = selectedGoal
                    }
                    withAnimation(.spring(duration: 0.3)) {
                        currentStep += 1
                    }
                } label: {
                    Text("Continue")
                }
                .buttonStyle(FajrPrimaryButtonStyle())
            } else {
                Button {
                    finishOnboarding(openPaywall: false)
                } label: {
                    Text("Enter FajrClub Free")
                }
                .buttonStyle(FajrPrimaryButtonStyle())

                Button {
                    finishOnboarding(openPaywall: true)
                } label: {
                    Text("Explore Pro 7-Day Free Trial")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FajrTheme.horizonGold)
                }
                .padding(.top, 2)
            }

            if currentStep > 0 {
                Button("Back") {
                    withAnimation(.spring(duration: 0.25)) {
                        currentStep -= 1
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FajrTheme.textSecondary)
            }
        }
    }

    private func finishOnboarding(openPaywall: Bool) {
        HapticEngine.success()
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            appState.preferences.displayName = trimmed
        }
        appState.preferences.wakeGoalDescription = selectedGoal
        appState.preferences.hasCompletedOnboarding = true
        Task {
            _ = await appState.notificationService.requestAuthorization()
            await appState.syncAlarms()
            await appState.syncNotifications()
            appState.syncFocusShield()
            if openPaywall {
                appState.presentPaywall(headline: "Start your 7-day Ramadan Pro trial")
            }
        }
    }
}
