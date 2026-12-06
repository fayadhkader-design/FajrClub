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
        "Build a consistent 30-day Fajr habit",
        "Stop snoozing past Sunrise",
        "Pray Fajr with friends or an MSA"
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
                    VStack(alignment: .leading, spacing: 22) {
                        switch currentStep {
                        case 0: stepOneGoal
                        case 1: stepTwoCalculation
                        case 2: stepThreePermissions
                        default: stepFourSchedulePreview
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 22)
                }

                VStack(spacing: 0) {
                    FajrHairline()
                    footerControls
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 18)
                }
                .background(FajrTheme.canvas)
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
        VStack(spacing: 10) {
            HStack {
                Text("FajrClub")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FajrTheme.textPrimary)
                Spacer()
                Text("\(currentStep + 1) of 4")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(index <= currentStep ? FajrTheme.accent : FajrTheme.surfaceElevated)
                        .frame(height: 3)
                }
            }
        }
    }

    // MARK: - Step 1: Welcome & Goal

    private var stepOneGoal: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Wake up for Fajr.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Silent-Mode alarms, local prayer times, and quiet accountability with no ads or tracking.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                FajrSectionTitle("Your Name", trailing: "Optional")

                TextField("First name for clubs", text: $displayName)
                    .textInputAutocapitalization(.words)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .fajrGroup()
                    .foregroundStyle(FajrTheme.textPrimary)
            }

            VStack(alignment: .leading, spacing: 8) {
                FajrSectionTitle("Primary Focus")

                VStack(spacing: 0) {
                    ForEach(Array(wakeGoals.enumerated()), id: \.element) { index, goal in
                        let isSelected = selectedGoal == goal
                        Button {
                            HapticEngine.selection()
                            selectedGoal = goal
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3.weight(.light))
                                    .foregroundStyle(isSelected ? FajrTheme.accent : FajrTheme.textTertiary)
                                Text(goal)
                                    .font(.body)
                                    .foregroundStyle(FajrTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < wakeGoals.count - 1 {
                            FajrHairline(leadingInset: 50)
                        }
                    }
                }
                .fajrGroup()
            }
        }
    }

    // MARK: - Step 2: Calculation Method

    private var stepTwoCalculation: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Calculation Method")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Computed offline on your iPhone. You can change this anytime in Settings.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Live Fajr & Maghrib preview strip
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    Text("Fajr")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(appState.todaySchedule.fajr))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.accent)
                }
                .frame(maxWidth: .infinity)

                Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 32)

                VStack(spacing: 3) {
                    Text("Maghrib")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(appState.todaySchedule.maghrib))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 14)
            .fajrGroup()

            VStack(spacing: 0) {
                ForEach(Array(CalculationMethod.allCases.enumerated()), id: \.element.id) { index, method in
                    let selected = appState.preferences.calculationMethod == method
                    Button {
                        HapticEngine.selection()
                        appState.preferences.calculationMethod = method
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(method.displayName)
                                    .font(.body)
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text(method.subtitle)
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
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < CalculationMethod.allCases.count - 1 {
                        FajrHairline(leadingInset: 16)
                    }
                }
            }
            .fajrGroup()

            VStack(alignment: .leading, spacing: 8) {
                FajrSectionTitle("Asr Madhhab")

                Picker("Asr Madhhab", selection: Binding(
                    get: { appState.preferences.asrMadhhab },
                    set: { appState.preferences.asrMadhhab = $0 }
                )) {
                    ForEach(AsrMadhhab.allCases) { madhhab in
                        Text(madhhab.shortName).tag(madhhab)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    // MARK: - Step 3: Location & Alarms

    private var stepThreePermissions: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Location & Alarms")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Allow location for accurate local times and alarm access so Fajr rings through Silent Mode.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Location group
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Location", systemImage: "location")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text(appState.locationService.activeLocation.cityName)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }

                Text("Coordinates stay on your iPhone and are never sent to any server.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        HapticEngine.light()
                        appState.preferences.manualLocation = nil
                        appState.locationService.requestLocationPermissionAndFix()
                    } label: {
                        Text("Use GPS")
                    }
                    .buttonStyle(FajrSecondaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        showCitySearchSheet = true
                    } label: {
                        Text("Choose City")
                    }
                    .buttonStyle(FajrSecondaryButtonStyle())
                }
            }
            .padding(16)
            .fajrGroup()

            // Alarm access group
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Silent-Mode Alarms", systemImage: "alarm")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    if appState.alarmService.isAuthorized {
                        Label("Allowed", systemImage: "checkmark")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.sage)
                    }
                }

                Text("Lets Fajr and Suhoor alarms ring even when Silent Mode or Sleep Focus is on.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)

                Button {
                    Task {
                        let granted = await appState.alarmService.requestAuthorization()
                        if granted {
                            await appState.syncAlarms()
                        }
                    }
                } label: {
                    Text(appState.alarmService.isAuthorized ? "Alarms Enabled" : "Allow Alarms")
                }
                .buttonStyle(
                    FajrPrimaryButtonStyle(
                        tint: appState.alarmService.isAuthorized ? FajrTheme.sage.opacity(0.16) : FajrTheme.accent,
                        foreground: appState.alarmService.isAuthorized ? FajrTheme.sage : FajrTheme.onAccent
                    )
                )
            }
            .padding(16)
            .fajrGroup()

            // Optional MSA Partner Code
            VStack(alignment: .leading, spacing: 10) {
                FajrSectionTitle("MSA Partner Code", trailing: "Optional")

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        TextField("e.g. UNCMSA", text: $msaCodeInput)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(FajrType.code)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(FajrTheme.surfaceElevated)
                            )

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
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                        .padding(.horizontal, 8)
                    }

                    Text(codeStatusText ?? "20% of net Pro proceeds support your MSA's Ramadan Iftar fund.")
                        .font(.footnote)
                        .foregroundStyle(codeStatusText != nil ? FajrTheme.sage : FajrTheme.textSecondary)
                }
                .padding(14)
                .fajrGroup()
            }
        }
    }

    // MARK: - Step 4: Today's Schedule Preview

    private var stepFourSchedulePreview: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Today's Schedule")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("\(appState.todaySchedule.location.cityName) · \(appState.todaySchedule.method.shortName)")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(appState.todaySchedule.entries.enumerated()), id: \.element.id) { index, entry in
                    HStack(spacing: 12) {
                        Image(systemName: entry.prayer.sfSymbol)
                            .font(.body)
                            .foregroundStyle(entry.prayer == .fajr ? FajrTheme.accent : FajrTheme.textSecondary)
                            .frame(width: 24)
                        Text(entry.prayer.displayName)
                            .font(.body)
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        Text(FajrDateFormatting.timeString(entry.time))
                            .font(FajrType.timeValue)
                            .foregroundStyle(entry.prayer == .fajr ? FajrTheme.accent : FajrTheme.textPrimary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)

                    if index < appState.todaySchedule.entries.count - 1 {
                        FajrHairline(leadingInset: 52)
                    }
                }
            }
            .fajrGroup()

            VStack(alignment: .leading, spacing: 12) {
                Text("Test your alarm")
                    .font(.headline)
                    .foregroundStyle(FajrTheme.textPrimary)
                Text("Run a quick 5-second test now so you know how it sounds in Silent Mode.")
                    .font(.footnote)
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
                        Label("Ringing in \(remaining)s...", systemImage: "bell")
                    } else {
                        Label("Test Alarm (5s)", systemImage: "bell")
                    }
                }
                .buttonStyle(FajrSecondaryButtonStyle())
            }
            .padding(16)
            .fajrGroup()
        }
    }

    // MARK: - Footer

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
                    withAnimation(.easeOut(duration: 0.22)) {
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
                    Text("Get Started")
                }
                .buttonStyle(FajrPrimaryButtonStyle())

                Button {
                    finishOnboarding(openPaywall: true)
                } label: {
                    Text("Try Pro Free for 7 Days")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.accent)
                }
                .padding(.top, 2)
            }

            if currentStep > 0 {
                Button("Back") {
                    withAnimation(.easeOut(duration: 0.2)) {
                        currentStep -= 1
                    }
                }
                .font(.footnote)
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
                appState.presentPaywall(headline: "Start your 7-day free trial.")
            }
        }
    }
}
