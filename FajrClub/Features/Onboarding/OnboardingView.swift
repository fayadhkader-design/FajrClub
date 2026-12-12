import SwiftUI

public struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isNameFocused: Bool

    @State private var currentStep = 0
    @State private var isMovingForward = true
    @State private var displayName = ""
    @State private var sleeperProfile: FajrSleeperProfile = .snoozer
    @State private var mainObstacle: FajrMainObstacle = .silentMode
    @State private var didManuallyChooseMethod = false
    @State private var showCitySearchSheet = false
    @State private var showMethodSheet = false
    @State private var showPartnerCodeField = false
    @State private var msaCodeInput = ""
    @State private var codeStatusText: String?
    @State private var contactInviteStatus: String?
    @State private var invitedFriendsCount = 0
    @State private var contactInvitePresenter = ContactInvitePresenter()

    private let totalSteps = 6

    public init() {}

    private var stepTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let insertionEdge: Edge = isMovingForward ? .trailing : .leading
        let removalEdge: Edge = isMovingForward ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: insertionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            VStack(spacing: 0) {
                progressHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 14)

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        Color.clear
                            .frame(height: 0)
                            .id("onboardingTop")

                        ZStack {
                            stepContent(for: currentStep)
                                .id(currentStep)
                                .transition(stepTransition)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: currentStep) { _, _ in
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("onboardingTop", anchor: .top)
                        }
                    }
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
        }
        .onChange(of: appState.locationService.activeLocation) { _, newLocation in
            if !didManuallyChooseMethod {
                appState.preferences.calculationMethod = CalculationMethod.recommended(
                    forLatitude: newLocation.latitude,
                    longitude: newLocation.longitude
                )
            }
        }
        .sheet(isPresented: $showCitySearchSheet) {
            CitySearchSheet { selected in
                appState.preferences.manualLocation = selected
                if let selected {
                    if !didManuallyChooseMethod {
                        appState.preferences.calculationMethod = CalculationMethod.recommended(
                            forLatitude: selected.latitude,
                            longitude: selected.longitude
                        )
                    }
                } else {
                    appState.locationService.requestLocationPermissionAndFix()
                }
            }
        }
        .sheet(isPresented: $showMethodSheet) {
            methodPickerSheet
        }
    }

    @ViewBuilder
    private func stepContent(for step: Int) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            switch step {
            case 0: stepOneWelcome
            case 1: stepTwoSleeperProfile
            case 2: stepThreeObstacle
            case 3: stepFourSetup
            case 4: stepFiveInviteFriends
            default: stepSixPlanSummary
            }
        }
    }

    // MARK: - Progress Bar

    private var progressHeader: some View {
        VStack(spacing: 12) {
            HStack {
                if currentStep > 0 {
                    Button {
                        HapticEngine.light()
                        goBack()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.footnote.weight(.semibold))
                            Text("Back")
                                .font(.subheadline)
                        }
                        .foregroundStyle(FajrTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                } else {
                    Text("FajrClub")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.textPrimary)
                        .transition(.opacity)
                }

                Spacer()

                Text("\(currentStep + 1) of \(totalSteps)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .animation(.easeOut(duration: 0.2), value: currentStep > 0)

            HStack(spacing: 6) {
                ForEach(0..<totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= currentStep ? FajrTheme.accent : FajrTheme.surfaceElevated)
                        .frame(height: 3.5)
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: currentStep)
                }
            }
        }
    }

    // MARK: - Step 1: Calm Welcome

    private var stepOneWelcome: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Wake up for Fajr.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Silent-Mode alarms, local prayer times, and quiet accountability, tailored to your sleep in under a minute.")
                    .font(.body)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 12)

            VStack(alignment: .leading, spacing: 8) {
                FajrSectionTitle("Your First Name", trailing: "Optional")

                TextField("Used only if you join a club", text: $displayName)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.continue)
                    .focused($isNameFocused)
                    .onSubmit {
                        HapticEngine.light()
                        advanceStep()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .fajrGroup()
                    .foregroundStyle(FajrTheme.textPrimary)
            }
        }
    }

    // MARK: - Step 2: Sleep Profile

    private var stepTwoSleeperProfile: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("How hard is Fajr for you?")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("We'll tune your alarm tone, offset, and pre-Sunrise safety net automatically.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(FajrSleeperProfile.allCases.enumerated()), id: \.element.id) { index, profile in
                    let selected = sleeperProfile == profile
                    Button {
                        HapticEngine.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            sleeperProfile = profile
                        }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.title3.weight(.light))
                                .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.textTertiary)
                                .scaleEffect(selected ? 1.05 : 1.0)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.title)
                                    .font(.body.weight(selected ? .semibold : .medium))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text(profile.subtitle)
                                    .font(.footnote)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .background(selected ? FajrTheme.accent.opacity(0.08) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < FajrSleeperProfile.allCases.count - 1 {
                        FajrHairline(leadingInset: 50)
                    }
                }
            }
            .fajrGroup()
        }
    }

    // MARK: - Step 3: Biggest Obstacle

    private var stepThreeObstacle: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What usually gets in your way?")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("We'll prioritize the right defaults so the app stays simple from day one.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(FajrMainObstacle.allCases.enumerated()), id: \.element.id) { index, obstacle in
                    let selected = mainObstacle == obstacle
                    Button {
                        HapticEngine.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            mainObstacle = obstacle
                        }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.title3.weight(.light))
                                .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.textTertiary)
                                .scaleEffect(selected ? 1.05 : 1.0)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(obstacle.title)
                                    .font(.body.weight(selected ? .semibold : .medium))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text(obstacle.subtitle)
                                    .font(.footnote)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .background(selected ? FajrTheme.accent.opacity(0.08) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < FajrMainObstacle.allCases.count - 1 {
                        FajrHairline(leadingInset: 50)
                    }
                }
            }
            .fajrGroup()
        }
    }

    // MARK: - Step 4: Location (Auto-Detects Method) & Alarms

    private var stepFourSetup: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Location & Alarms")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Location stays on your iPhone and automatically selects the right calculation method for your region.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Location + auto-detected calculation method
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Location", systemImage: "location")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    if appState.locationService.isLocating {
                        ProgressView()
                            .controlSize(.small)
                            .tint(FajrTheme.accent)
                    } else {
                        Text(appState.locationService.activeLocation.cityName)
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }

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

                FajrHairline()

                HStack {
                    Text("\(appState.preferences.calculationMethod.shortName) · \(appState.preferences.asrMadhhab.shortName)")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Spacer()
                    Button("Change") {
                        showMethodSheet = true
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(FajrTheme.accent)
                }
            }
            .padding(16)
            .fajrGroup()

            // Silent-Mode Alarm access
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

                Text("Allows Fajr to ring clearly even when Silent Mode or Sleep Focus is on.")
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
        }
    }

    // MARK: - Step 5: Invite Friends (Skippable)

    private var stepFiveInviteFriends: some View {
        let userInitial = displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
            .map { String($0).uppercased() } ?? "Y"

        return VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Fajr is easier together.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Select friends or family from your Contacts to invite into your FajrClub circle. You can always skip and do this later.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Quiet architectural Dawn Circle preview card
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(FajrTheme.sage.opacity(0.16))
                                .frame(width: 52, height: 52)
                            Circle()
                                .stroke(FajrTheme.sage, lineWidth: 1.75)
                                .frame(width: 52, height: 52)
                            Text(userInitial)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(FajrTheme.sage)
                        }
                        Text("You")
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textPrimary)
                    }

                    ForEach(0..<3, id: \.self) { index in
                        let lit = index < invitedFriendsCount
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(lit ? FajrTheme.accent.opacity(0.14) : FajrTheme.surfaceElevated)
                                    .frame(width: 52, height: 52)
                                if lit {
                                    Circle()
                                        .stroke(FajrTheme.accent, lineWidth: 1.5)
                                        .frame(width: 52, height: 52)
                                    Image(systemName: "checkmark")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(FajrTheme.accent)
                                } else {
                                    Circle()
                                        .stroke(FajrTheme.separator, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                        .frame(width: 52, height: 52)
                                    Image(systemName: "plus")
                                        .font(.subheadline)
                                        .foregroundStyle(FajrTheme.textTertiary)
                                }
                            }
                            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: invitedFriendsCount)

                            Text(lit ? "Invited" : "Friend")
                                .font(.caption)
                                .foregroundStyle(lit ? FajrTheme.accent : FajrTheme.textTertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)

                FajrHairline()

                HStack(spacing: 10) {
                    Image(systemName: "lock")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textTertiary)
                    Text("Only the contacts you tap are opened in Messages. Nothing is uploaded or stored.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .fajrGroup()

            if let contactInviteStatus {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.sage)
                    Text(contactInviteStatus)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.sage)
                }
                .padding(.horizontal, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: - Step 6: Personalized Fajr Plan Summary

    private var stepSixPlanSummary: some View {
        let nextFajrAlarm = appState.tomorrowSchedule.fajr.addingTimeInterval(
            Double(appState.preferences.fajrAlarmOffsetMinutes) * 60
        )
        let bedtime = FajrBedtimeCalculator.bedtime(
            forFajrAlarm: nextFajrAlarm,
            cycles: appState.preferences.sleepCycleGoal
        )

        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Fajr Plan")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("\(appState.todaySchedule.location.cityName) · \(appState.todaySchedule.method.shortName)")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Key Dawn & Bedtime Metrics
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    Text("Tomorrow's Fajr")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(nextFajrAlarm))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.accent)
                }
                .frame(maxWidth: .infinity)

                Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 34)

                VStack(spacing: 3) {
                    Text("Target Bedtime")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(bedtime))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 16)
            .fajrGroup()

            // Auto-configured highlights
            VStack(spacing: 0) {
                planRow(title: "Alarm Sound", value: appState.preferences.alarmTone.displayName)
                FajrHairline(leadingInset: 16)
                planRow(
                    title: "Alarm Offset",
                    value: appState.preferences.fajrAlarmOffsetMinutes == 0
                        ? "At Fajr"
                        : "\(abs(appState.preferences.fajrAlarmOffsetMinutes)) min before"
                )
                FajrHairline(leadingInset: 16)
                planRow(
                    title: "Fajr Last Call",
                    value: "\(appState.preferences.preSunriseLastCallMinutes) min before Sunrise"
                )
                FajrHairline(leadingInset: 16)
                planRow(
                    title: "Bedtime Reminder",
                    value: appState.preferences.bedtimeWindDownReminderEnabled ? "On (15m before)" : "Off"
                )
            }
            .fajrGroup()

            // Quick 5-second test button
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
                    Label("Test Silent-Mode Alarm (5s)", systemImage: "bell")
                }
            }
            .buttonStyle(FajrSecondaryButtonStyle())

            // Discreet optional partner code disclosure
            if showPartnerCodeField {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        TextField("MSA or creator code", text: $msaCodeInput)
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
                        .padding(.horizontal, 6)
                    }

                    if let codeStatusText {
                        Text(codeStatusText)
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.sage)
                    }
                }
                .padding(14)
                .fajrGroup()
            } else {
                Button("Have an MSA or creator code?") {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showPartnerCodeField = true
                    }
                }
                .font(.footnote)
                .foregroundStyle(FajrTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }

    private func planRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(FajrTheme.textPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    // MARK: - Optional Calculation Method Override Sheet

    private var methodPickerSheet: some View {
        NavigationStack {
            Form {
                Section("Calculation Method") {
                    ForEach(CalculationMethod.allCases) { method in
                        let selected = appState.preferences.calculationMethod == method
                        Button {
                            HapticEngine.selection()
                            didManuallyChooseMethod = true
                            appState.preferences.calculationMethod = method
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(method.displayName)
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
                        }
                        .listRowBackground(FajrTheme.surface)
                    }
                }

                Section("Asr Madhhab") {
                    Picker("Asr Madhhab", selection: Binding(
                        get: { appState.preferences.asrMadhhab },
                        set: { appState.preferences.asrMadhhab = $0 }
                    )) {
                        ForEach(AsrMadhhab.allCases) { madhhab in
                            Text(madhhab.displayName).tag(madhhab)
                        }
                    }
                    .listRowBackground(FajrTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FajrDawnCanvas())
            .navigationTitle("Prayer Calculation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showMethodSheet = false }
                }
            }
        }
    }

    // MARK: - Footer Navigation

    private var footerControls: some View {
        VStack(spacing: 10) {
            if currentStep == 4 {
                if invitedFriendsCount > 0 {
                    Button {
                        HapticEngine.light()
                        advanceStep()
                    } label: {
                        Text("Continue")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        launchContactInvite()
                    } label: {
                        Text("Invite More Friends")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .padding(.top, 2)
                } else {
                    Button {
                        HapticEngine.light()
                        launchContactInvite()
                    } label: {
                        Label("Select Friends from Contacts", systemImage: "person.crop.circle.badge.plus")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        advanceStep()
                    } label: {
                        Text("Skip for now")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    .padding(.top, 2)
                }
            } else if currentStep < totalSteps - 1 {
                Button {
                    HapticEngine.light()
                    advanceStep()
                } label: {
                    Text(currentStep == 0 && displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Get Started" : "Continue")
                }
                .buttonStyle(FajrPrimaryButtonStyle())
            } else {
                Button {
                    finishOnboarding(openPaywall: false)
                } label: {
                    Text("Enter FajrClub")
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
        }
    }

    private func launchContactInvite() {
        let body = ClubInviteMessageBuilder.generalAppInvite(senderName: displayName)
        contactInvitePresenter.startInvite(messageBody: body) { outcome in
            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                switch outcome {
                case .sent(let count):
                    invitedFriendsCount += count
                    contactInviteStatus = "Sent invite to \(count) \(count == 1 ? "friend" : "friends")."
                    HapticEngine.success()
                case .copiedFallback(let count):
                    invitedFriendsCount += count
                    contactInviteStatus = "Invite copied for \(count) \(count == 1 ? "friend" : "friends"). Paste in Messages to send."
                    HapticEngine.light()
                case .failed(let reason):
                    contactInviteStatus = reason
                case .cancelled:
                    break
                }
            }
        }
    }

    private func goBack() {
        guard currentStep > 0 else { return }
        isNameFocused = false
        isMovingForward = false
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
            currentStep -= 1
        }
    }

    private func advanceStep() {
        isNameFocused = false
        if currentStep == 0 {
            let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                appState.preferences.displayName = trimmed
            }
        }
        if currentStep == 3 || currentStep == 4 {
            // Apply personalized profile cleanly before displaying Step 6 ("Your Fajr Plan")
            appState.preferences.applyOnboardingProfile(
                sleeper: sleeperProfile,
                obstacle: mainObstacle,
                location: appState.locationService.activeLocation,
                didManuallyChooseMethod: didManuallyChooseMethod,
                isPro: appState.subscriptionService.isPro
            )
        }
        isMovingForward = true
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
            currentStep += 1
        }
    }

    private func finishOnboarding(openPaywall: Bool) {
        HapticEngine.success()
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            appState.preferences.displayName = trimmed
        }
        appState.preferences.applyOnboardingProfile(
            sleeper: sleeperProfile,
            obstacle: mainObstacle,
            location: appState.locationService.activeLocation,
            didManuallyChooseMethod: didManuallyChooseMethod,
            isPro: appState.subscriptionService.isPro
        )
        withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) {
            appState.preferences.hasCompletedOnboarding = true
        }

        Task {
            _ = await appState.notificationService.requestAuthorization()
            await appState.syncAlarms()
            await appState.syncNotifications()
            appState.syncFocusShield()
            if openPaywall {
                try? await Task.sleep(for: .milliseconds(1250))
                appState.presentPaywall(headline: "Start your 7-day free trial.")
            }
        }
    }
}
