import FamilyControls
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
    @State private var didApplyProfileDefaults = false
    @State private var showCitySearchSheet = false
    @State private var showMethodSheet = false
    @State private var showPartnerCodeField = false
    @State private var msaCodeInput = ""
    @State private var codeStatusText: String?
    @State private var contactInviteStatus: String?
    @State private var invitedFriendsCount = 0
    @State private var contactInvitePresenter = ContactInvitePresenter()
    @State private var showShieldPicker = false
    @State private var draftShieldSelection = FamilyActivitySelection()
    @State private var shieldSetupNote: String?

    private let totalSteps = 8
    private let quickFajrOffsets = [-10, 0, 10]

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
                    footerControls
                        .padding(.horizontal, 22)
                        .padding(.top, 12)
                        .padding(.bottom, 18)
                }
                .background(
                    LinearGradient(
                        colors: [FajrTheme.canvas.opacity(0), FajrTheme.canvas, FajrTheme.canvas],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .bottom)
                )
            }
        }
        .onAppear {
            displayName = appState.preferences.displayName
            appState.focusShieldService.refreshState()
            draftShieldSelection = appState.focusShieldService.selection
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
        .onDisappear {
            appState.alarmService.stopTonePreview()
        }
        .sheet(isPresented: $showMethodSheet) {
            methodPickerSheet
        }
        .familyActivityPicker(
            headerText: appState.subscriptionService.isPro
                ? "Choose apps or categories to pause during prayer times."
                : "Free includes 1 app (e.g. TikTok, Instagram, or Discord). Pro unlocks unlimited apps.",
            isPresented: $showShieldPicker,
            selection: $draftShieldSelection
        )
        .onChange(of: showShieldPicker) { _, isPresented in
            if !isPresented {
                let shield = appState.focusShieldService
                let accepted = shield.applySelection(
                    draftShieldSelection,
                    isPro: appState.subscriptionService.isPro
                )
                if accepted {
                    if !shield.selectionSummary.isEmpty {
                        shield.config.salahWindowEnabled = true
                        shield.config.salahWindowMinutes = 15
                        if shield.config.shieldedPrayers.isEmpty {
                            shield.config.shieldedPrayers = Set(Prayer.allCases)
                        }
                    }
                    appState.syncFocusShield()
                    shieldSetupNote = shield.selectionSummary.isEmpty
                        ? nil
                        : "15-minute prayer focus armed for \(shield.selectionSummary.totalCount) \(shield.selectionSummary.totalCount == 1 ? "item" : "items")."
                } else {
                    draftShieldSelection = shield.selection
                    shieldSetupNote = "Free includes 1 app. Pick 1 app now, or unlock unlimited apps with Pro."
                }
            }
        }
    }

    @ViewBuilder
    private func stepContent(for step: Int) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            switch step {
            case 0: stepOneWelcome
            case 1: stepTwoSleeperProfile
            case 2: stepThreeObstacle
            case 3: stepFourLocation
            case 4: stepFiveFajrAlarmSetup
            case 5: stepSixFocusShieldSetup
            case 6: stepSevenInviteFriends
            default: stepEightPlanSummary
            }
        }
    }

    // MARK: - Progress Bar

    private var progressHeader: some View {
        let progress = Double(currentStep + 1) / Double(totalSteps)

        return HStack(spacing: 14) {
            Button {
                HapticEngine.light()
                goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FajrTheme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(
                        Circle()
                            .fill(FajrTheme.surfaceElevated)
                    )
            }
            .buttonStyle(.plain)
            .opacity(currentStep > 0 ? 1 : 0)
            .disabled(currentStep == 0)
            .accessibilityLabel("Back")
            .accessibilityHidden(currentStep == 0)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(FajrTheme.surfaceElevated)
                    Capsule(style: .continuous)
                        .fill(FajrTheme.accent)
                        .frame(width: max(12, geo.size.width * progress))
                        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: currentStep)
                }
            }
            .frame(height: 4)

            // Balanced trailing spacer so the progress track stays optically centered
            Color.clear
                .frame(width: 32, height: 32)
        }
    }

    // MARK: - Step 1: Calm Welcome

    private var stepOneWelcome: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 18) {
                OnboardingDawnMark()
                    .padding(.top, 14)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Wake up for Fajr.")
                        .font(FajrType.editorialLarge)
                        .foregroundStyle(FajrTheme.textPrimary)

                    Text("Silent-Mode alarms, offline prayer times, and quiet accountability, tailored to your mornings in under a minute.")
                        .font(.body)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("What should we call you?")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FajrTheme.textSecondary)

                TextField("First name (optional)", text: $displayName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .focused($isNameFocused)
                    .onSubmit {
                        HapticEngine.light()
                        advanceStep()
                    }
                    .font(.body)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 15)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(FajrTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isNameFocused ? FajrTheme.accent : FajrTheme.border, lineWidth: isNameFocused ? 1.25 : 0.75)
                    )
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Only shown if you join a Fajr circle.")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textTertiary)
                    .padding(.horizontal, 2)
            }
        }
    }

    // MARK: - Step 2: Sleep Profile

    private var stepTwoSleeperProfile: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 8) {
                Text("How hard is Fajr for you?")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("We'll tune your alarm sound, timing, and pre-Sunrise safety net automatically.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            VStack(spacing: 12) {
                ForEach(FajrSleeperProfile.allCases) { profile in
                    onboardingChoiceCard(
                        icon: sleeperIcon(for: profile),
                        title: profile.title,
                        subtitle: profile.subtitle,
                        isSelected: sleeperProfile == profile
                    ) {
                        HapticEngine.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            sleeperProfile = profile
                        }
                    }
                }
            }
        }
    }

    // MARK: - Step 3: Biggest Obstacle

    private var stepThreeObstacle: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What usually gets in your way?")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("We'll set the right defaults so the app stays calm from day one.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            VStack(spacing: 12) {
                ForEach(FajrMainObstacle.allCases) { obstacle in
                    onboardingChoiceCard(
                        icon: obstacleIcon(for: obstacle),
                        title: obstacle.title,
                        subtitle: obstacle.subtitle,
                        isSelected: mainObstacle == obstacle
                    ) {
                        HapticEngine.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            mainObstacle = obstacle
                        }
                    }
                }
            }
        }
    }

    private func onboardingChoiceCard(
        icon: String,
        title: String,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.body.weight(.medium))
                    .foregroundStyle(isSelected ? FajrTheme.accent : FajrTheme.textSecondary)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? FajrTheme.accent.opacity(0.14) : FajrTheme.surfaceElevated)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.body.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(FajrTheme.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.light))
                    .foregroundStyle(isSelected ? FajrTheme.accent : FajrTheme.borderStrong)
                    .scaleEffect(isSelected ? 1.05 : 1.0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? FajrTheme.accent.opacity(0.07) : FajrTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? FajrTheme.accent : FajrTheme.border, lineWidth: isSelected ? 1.5 : 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func sleeperIcon(for profile: FajrSleeperProfile) -> String {
        switch profile {
        case .light: "sunrise"
        case .snoozer: "alarm"
        case .deep: "moon.zzz"
        }
    }

    private func obstacleIcon(for obstacle: FajrMainObstacle) -> String {
        switch obstacle {
        case .lateScrolling: "iphone"
        case .silentMode: "bell.slash"
        case .wakingAlone: "person.2"
        }
    }

    // MARK: - Step 4: Location (Auto-Detects Regional Calculation Method)

    private var stepFourLocation: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Prayer Times")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Location stays on your iPhone and automatically selects the right calculation method for your region.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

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

            // Live tomorrow Fajr + Sunrise preview for instant reassurance
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    Text("Tomorrow's Fajr")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(appState.tomorrowSchedule.fajr))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.accent)
                }
                .frame(maxWidth: .infinity)

                Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 32)

                VStack(spacing: 3) {
                    Text("Sunrise")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(appState.tomorrowSchedule.sunrise))
                        .font(FajrType.metricValue)
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 14)
            .fajrGroup()
        }
    }

    // MARK: - Step 5: Interactive Fajr Alarm Setup

    private var stepFiveFajrAlarmSetup: some View {
        let previewAlarmTime = appState.tomorrowSchedule.fajr.addingTimeInterval(
            Double(appState.preferences.fajrAlarmOffsetMinutes) * 60
        )

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Set Up Your Fajr Alarm")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("We pre-tuned your alarm from your sleep profile. Adjust the offset, preview your sound, and allow Silent-Mode access.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Live Fajr alarm toggle + offset pills
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(
                    get: { appState.preferences.fajrAlarmEnabled },
                    set: { appState.preferences.fajrAlarmEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fajr Alarm")
                            .font(.headline)
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(
                            appState.preferences.fajrAlarmEnabled
                                ? "Rings tomorrow at \(FajrDateFormatting.timeString(previewAlarmTime))"
                                : "Off · You can still keep prayer banners"
                        )
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(appState.preferences.fajrAlarmEnabled ? FajrTheme.accent : FajrTheme.textSecondary)
                    }
                }
                .tint(FajrTheme.accent)

                if appState.preferences.fajrAlarmEnabled {
                    FajrHairline()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Alarm Timing")
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textSecondary)

                        HStack(spacing: 6) {
                            ForEach(quickFajrOffsets, id: \.self) { offset in
                                let selected = appState.preferences.fajrAlarmOffsetMinutes == offset
                                Button {
                                    HapticEngine.selection()
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                        appState.preferences.fajrAlarmOffsetMinutes = offset
                                    }
                                } label: {
                                    Text(offset == 0 ? "At Fajr" : (offset < 0 ? "\(abs(offset))m early" : "+\(offset)m"))
                                        .font(.caption.weight(.medium).monospacedDigit())
                                        .foregroundStyle(selected ? FajrTheme.onAccent : FajrTheme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(selected ? FajrTheme.accent : FajrTheme.surfaceElevated)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    FajrHairline()

                    VStack(spacing: 0) {
                        ForEach(Array(AlarmTone.allCases.enumerated()), id: \.element.id) { index, tone in
                            let selected = appState.preferences.alarmTone == tone
                            let playing = appState.alarmService.previewingTone == tone
                            HStack(spacing: 12) {
                                Button {
                                    HapticEngine.selection()
                                    appState.preferences.alarmTone = tone
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                            .font(.body)
                                            .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.textTertiary)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(tone.displayName)
                                                .font(.subheadline.weight(selected ? .semibold : .regular))
                                                .foregroundStyle(FajrTheme.textPrimary)
                                            Text(tone.subtitle)
                                                .font(.caption)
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
                            .padding(.vertical, 10)

                            if index < AlarmTone.allCases.count - 1 {
                                FajrHairline(leadingInset: 30)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .fajrGroup()

            // Silent-Mode permission + quick 5s test
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Silent-Mode Access", systemImage: "bell.badge")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    if appState.alarmService.isAuthorized {
                        Label("Allowed", systemImage: "checkmark")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.sage)
                    }
                }

                Text("Lets Fajr ring reliably even when Silent Mode or Sleep Focus is on.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        Task {
                            let granted = await appState.alarmService.requestAuthorization()
                            if granted {
                                await appState.syncAlarms()
                            }
                        }
                    } label: {
                        Text(appState.alarmService.isAuthorized ? "Enabled" : "Allow Alarms")
                    }
                    .buttonStyle(
                        FajrPrimaryButtonStyle(
                            tint: appState.alarmService.isAuthorized ? FajrTheme.sage.opacity(0.16) : FajrTheme.accent,
                            foreground: appState.alarmService.isAuthorized ? FajrTheme.sage : FajrTheme.onAccent
                        )
                    )

                    Button {
                        HapticEngine.medium()
                        appState.alarmService.stopTonePreview()
                        let effectiveMission: WakeMissionType = (appState.preferences.wakeMission.isPro && !appState.subscriptionService.isPro)
                            ? .tapAwake
                            : appState.preferences.wakeMission
                        Task {
                            await appState.alarmService.scheduleFiveSecondTestAlarm(
                                mission: effectiveMission,
                                failsafeEnabled: false,
                                tone: appState.preferences.alarmTone
                            ) {
                                if effectiveMission != .none {
                                    appState.openWakeMission(mission: effectiveMission)
                                }
                            }
                        }
                    } label: {
                        if let remaining = appState.alarmService.testAlarmCountdownRemaining {
                            Text("In \(remaining)s...")
                        } else {
                            Text("Test (5s)")
                        }
                    }
                    .buttonStyle(FajrSecondaryButtonStyle())
                }
            }
            .padding(16)
            .fajrGroup()
        }
    }

    // MARK: - Step 6: Live Focus Shield Setup (15-Min Prayer Focus, Skippable)

    private var stepSixFocusShieldSetup: some View {
        let shield = appState.focusShieldService
        let summary = shield.selectionSummary

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Quiet distractions at prayer time.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Pause 1 distracting app (like TikTok, Instagram, or Discord) for 15 minutes when prayer starts. Checking off your prayer lifts it early.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            FocusShieldPreviewCard()

            VStack(alignment: .leading, spacing: 14) {
                // 1. Screen Time permission row
                HStack(spacing: 12) {
                    Image(systemName: shield.isAuthorized ? "checkmark.circle.fill" : "shield")
                        .font(.body)
                        .foregroundStyle(shield.isAuthorized ? FajrTheme.sage : FajrTheme.accent)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Screen Time Access")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(shield.isAuthorized ? "Ready on this iPhone" : "Required to pause your chosen app")
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }

                    Spacer()

                    if shield.isAuthorized {
                        Text("Allowed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FajrTheme.sage)
                    } else {
                        Button("Allow") {
                            Task {
                                let ok = await shield.requestAuthorization()
                                if ok {
                                    appState.syncFocusShield()
                                }
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                    }
                }

                FajrHairline(leadingInset: 34)

                // 2. Pick 1 Free App row
                HStack(spacing: 12) {
                    Image(systemName: summary.isEmpty ? "app.badge" : "checkmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(summary.isEmpty ? FajrTheme.textSecondary : FajrTheme.sage)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Paused App")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(summary.isEmpty ? "1 app included free" : "\(summary.totalCount) \(summary.totalCount == 1 ? "app" : "items") selected")
                            .font(.caption)
                            .foregroundStyle(summary.isEmpty ? FajrTheme.textSecondary : FajrTheme.sage)
                    }

                    Spacer()

                    Button(summary.isEmpty ? "Choose App" : "Edit") {
                        HapticEngine.light()
                        draftShieldSelection = shield.selection
                        showShieldPicker = true
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(shield.isAuthorized ? FajrTheme.accent : FajrTheme.textTertiary)
                    .disabled(!shield.isAuthorized)
                }

                if shield.isAuthorized && !summary.isEmpty {
                    FajrHairline(leadingInset: 34)

                    // 3. 15-Minute Salah Focus Window toggle
                    Toggle(isOn: Binding(
                        get: { shield.config.salahWindowEnabled },
                        set: { newValue in
                            shield.config.salahWindowEnabled = newValue
                            if newValue {
                                shield.config.salahWindowMinutes = 15
                                if shield.config.shieldedPrayers.isEmpty {
                                    shield.config.shieldedPrayers = Set(Prayer.allCases)
                                }
                            }
                            appState.syncFocusShield()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("15-Min Salah Focus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FajrTheme.textPrimary)
                            Text("Starts at each prayer time · Customizable later")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                    }
                    .tint(FajrTheme.sage)
                }
            }
            .padding(16)
            .fajrGroup()

            if let shieldSetupNote {
                Text(shieldSetupNote)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.sage)
                    .padding(.horizontal, 4)
            }
        }
    }

    // MARK: - Step 7: Invite Friends (Skippable)

    private var stepSevenInviteFriends: some View {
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

    // MARK: - Step 8: Personalized Fajr Plan Summary

    private var stepEightPlanSummary: some View {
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
            let shield = appState.focusShieldService
            let offsetValue: String = {
                guard appState.preferences.fajrAlarmEnabled else { return "Off" }
                let m = appState.preferences.fajrAlarmOffsetMinutes
                if m == 0 { return "At Fajr" }
                return m < 0 ? "\(abs(m)) min early" : "+\(m) min"
            }()
            let shieldValue: String = {
                if shield.isAuthorized && !shield.selectionSummary.isEmpty && shield.config.salahWindowEnabled {
                    return "\(shield.config.salahWindowMinutes)m · \(shield.selectionSummary.totalCount) \(shield.selectionSummary.totalCount == 1 ? "app" : "items")"
                }
                return "Set up anytime"
            }()

            VStack(spacing: 0) {
                planRow(
                    title: "Fajr Alarm",
                    value: appState.preferences.fajrAlarmEnabled
                        ? "\(appState.preferences.alarmTone.displayName) · \(offsetValue)"
                        : "Off"
                )
                FajrHairline(leadingInset: 16)
                planRow(title: "Focus Shield", value: shieldValue)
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
                        failsafeEnabled: effectiveMission != .none && appState.preferences.failsafeReRingEnabled && appState.subscriptionService.isPro,
                        tone: appState.preferences.alarmTone
                    ) {
                        if effectiveMission != .none {
                            appState.openWakeMission(mission: effectiveMission)
                        }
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
        let shield = appState.focusShieldService
        let shieldConfigured = shield.isAuthorized && !shield.selectionSummary.isEmpty

        return VStack(spacing: 10) {
            if currentStep == 5 {
                if shieldConfigured {
                    Button {
                        HapticEngine.light()
                        advanceStep()
                    } label: {
                        Text("Continue")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())
                } else if !shield.isAuthorized {
                    Button {
                        HapticEngine.light()
                        Task {
                            let ok = await shield.requestAuthorization()
                            if ok {
                                appState.syncFocusShield()
                            }
                        }
                    } label: {
                        Label("Allow Screen Time", systemImage: "shield")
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
                } else {
                    Button {
                        HapticEngine.light()
                        draftShieldSelection = shield.selection
                        showShieldPicker = true
                    } label: {
                        Text("Choose 1 Free App")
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
            } else if currentStep == 6 {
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
        appState.alarmService.stopTonePreview()
        isMovingForward = false
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
            currentStep -= 1
        }
    }

    private func advanceStep() {
        isNameFocused = false
        appState.alarmService.stopTonePreview()
        if currentStep == 0 {
            let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                appState.preferences.displayName = trimmed
            }
        }
        if currentStep == 3 && !didApplyProfileDefaults {
            // Seed personalized defaults once right before the interactive Fajr Alarm step
            didApplyProfileDefaults = true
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
        appState.alarmService.stopTonePreview()
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            appState.preferences.displayName = trimmed
        }
        if !didApplyProfileDefaults {
            didApplyProfileDefaults = true
            appState.preferences.applyOnboardingProfile(
                sleeper: sleeperProfile,
                obstacle: mainObstacle,
                location: appState.locationService.activeLocation,
                didManuallyChooseMethod: didManuallyChooseMethod,
                isPro: appState.subscriptionService.isPro
            )
        }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) {
            appState.preferences.hasCompletedOnboarding = true
        }

        Task {
            _ = await appState.notificationService.requestAuthorization()
            await appState.syncAlarms()
            await appState.syncNotifications()
            appState.syncFocusShield()
            if openPaywall {
                try? await Task.sleep(for: .milliseconds(2050))
                appState.presentPaywall(headline: "Start your 7-day free trial.")
            }
        }
    }
}

/// Compact mock screen illustrating what a paused app looks like during a 15-minute
/// Salah Focus Window so new users understand Focus Shield at a glance before granting Screen Time.
private struct FocusShieldPreviewCard: View {
    var body: some View {
        let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
        let surface = Color(red: 0.098, green: 0.098, blue: 0.112)
        let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
        let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
        let muted = Color(red: 0.647, green: 0.631, blue: 0.604)

        VStack(spacing: 12) {
            HStack {
                Text("15-Min Salah Focus Preview")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(muted)
                Spacer()
                Text("Lifts on check-in")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(copper)
            }

            VStack(spacing: 10) {
                Image(systemName: "moon")
                    .font(.title2.weight(.light))
                    .foregroundStyle(copper)

                VStack(spacing: 3) {
                    Text("Time for Salah")
                        .font(.system(.headline, design: .serif, weight: .semibold))
                        .foregroundStyle(ink)
                    Text("Distracting apps pause for 15 minutes at prayer time until you check in.")
                        .font(.caption)
                        .foregroundStyle(muted)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 8) {
                    Text("Stay Focused")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(canvas)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(copper))

                    Text("Unlock in FajrClub")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(copper)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(surface))
                }
                .padding(.top, 2)
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
            )
        }
        .padding(14)
        .fajrGroup()
    }
}

/// Minimal architectural horizon emblem used at the start of onboarding.
private struct OnboardingDawnMark: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            // Subtle rising half-arc
            Circle()
                .trim(from: 0.52, to: 0.98)
                .stroke(
                    FajrTheme.accent,
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )
                .frame(width: 40, height: 40)
                .offset(y: 16)

            // Crisp copper dawn dot
            Circle()
                .fill(FajrTheme.accent)
                .frame(width: 7, height: 7)
                .offset(y: -4)

            // Quiet horizon line
            Capsule(style: .continuous)
                .fill(FajrTheme.textTertiary.opacity(0.45))
                .frame(width: 54, height: 1.5)
        }
        .frame(width: 54, height: 28, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
