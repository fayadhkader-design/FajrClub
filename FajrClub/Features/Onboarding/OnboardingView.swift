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
    @State private var shieldLimitWarning: String?
    @State private var shieldPaywallPrompt: OnboardingPaywallPrompt?

    private var totalSteps: Int {
        appState.subscriptionService.isPro ? 8 : 9
    }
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
                    .padding(.bottom, currentStep == 8 ? 6 : 0)

                if currentStep == 8 {
                    PaywallView(
                        headline: "Upgrade to FajrClub Pro",
                        isEmbeddedInOnboarding: true
                    ) {
                        finishOnboarding(openPaywall: false)
                    }
                    .id(currentStep)
                    .transition(stepTransition)
                } else {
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
        }
        .onAppear {
            displayName = appState.preferences.displayName
            appState.focusShieldService.refreshState()
            draftShieldSelection = appState.focusShieldService.selection
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-onboardingStep"),
               idx + 1 < args.count,
               let step = Int(args[idx + 1]),
               (0..<totalSteps).contains(step) {
                currentStep = step
            }
            #endif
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
                : "Free includes 1 individual app (like TikTok or Instagram). Selecting All Apps, categories, or 2+ apps requires FajrClub Pro.",
            isPresented: $showShieldPicker,
            selection: $draftShieldSelection
        )
        .onChange(of: showShieldPicker) { _, isPresented in
            if !isPresented {
                let shield = appState.focusShieldService
                let attemptedSummary = FocusShieldStateStore.summary(for: draftShieldSelection)
                let accepted = shield.applySelection(
                    draftShieldSelection,
                    isPro: appState.subscriptionService.isPro
                )
                if accepted {
                    shieldLimitWarning = nil
                    if !shield.selectionSummary.isEmpty {
                        shield.config.salahWindowEnabled = true
                        shield.config.salahWindowMinutes = 15
                        if shield.config.shieldedPrayers.isEmpty {
                            shield.config.shieldedPrayers = Set(Prayer.allCases)
                        }
                    }
                    appState.syncFocusShield()
                } else {
                    draftShieldSelection = shield.selection
                    shieldLimitWarning = attemptedSummary.proUpgradeReason
                    HapticEngine.warning()
                    let headline = attemptedSummary.proPaywallHeadline
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        shieldPaywallPrompt = OnboardingPaywallPrompt(headline: headline)
                    }
                }
            }
        }
        .sheet(item: $shieldPaywallPrompt) { prompt in
            PaywallView(headline: prompt.headline)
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

            if currentStep == 8 {
                Button {
                    HapticEngine.light()
                    finishOnboarding(openPaywall: false)
                } label: {
                    Text("Skip")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .buttonStyle(.plain)
                .frame(minWidth: 32, minHeight: 32)
            } else {
                // Balanced trailing spacer so the progress track stays optically centered
                Color.clear
                    .frame(width: 32, height: 32)
            }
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
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your prayer times.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Calculated offline on your iPhone using the standard method for your region.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            // Calm hero preview floating cleanly on the canvas
            VStack(spacing: 12) {
                Text("Tomorrow's Fajr")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FajrTheme.textSecondary)

                Text(FajrDateFormatting.timeString(appState.tomorrowSchedule.fajr))
                    .font(.system(size: 52, weight: .light, design: .default).monospacedDigit())
                    .foregroundStyle(FajrTheme.textPrimary)
                    .contentTransition(.numericText())

                HStack(spacing: 8) {
                    Text("Sunrise \(FajrDateFormatting.timeString(appState.tomorrowSchedule.sunrise))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(FajrTheme.textTertiary)
                    Text("·")
                        .foregroundStyle(FajrTheme.textTertiary)
                    if appState.locationService.isLocating {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(FajrTheme.accent)
                    } else {
                        Text(appState.locationService.activeLocation.cityName)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.accent)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button {
                        HapticEngine.light()
                        appState.preferences.manualLocation = nil
                        appState.locationService.requestLocationPermissionAndFix()
                    } label: {
                        Label("Use My Location", systemImage: "location.fill")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(FajrSecondaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        showCitySearchSheet = true
                    } label: {
                        Label("Choose City", systemImage: "magnifyingglass")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(FajrSecondaryButtonStyle())
                }

                Button {
                    HapticEngine.light()
                    showMethodSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Text("\(appState.preferences.calculationMethod.shortName) · \(appState.preferences.asrMadhhab.shortName)")
                            .foregroundStyle(FajrTheme.textTertiary)
                        Text("Change")
                            .fontWeight(.medium)
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .font(.footnote)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Step 5: Apple Sleep-Style Fajr Alarm Setup

    private var stepFiveFajrAlarmSetup: some View {
        let previewAlarmTime = appState.tomorrowSchedule.fajr.addingTimeInterval(
            Double(appState.preferences.fajrAlarmOffsetMinutes) * 60
        )
        let offsetLabel: String = {
            let m = appState.preferences.fajrAlarmOffsetMinutes
            if m == 0 { return "At Fajr" }
            return m < 0 ? "\(abs(m))m before Fajr" : "\(m)m after Fajr"
        }()

        return VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Fajr alarm.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Rings reliably even in Silent Mode or Sleep Focus. Tap a sound to hear it.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            // Centered hero alarm time directly on canvas
            VStack(spacing: 10) {
                Text(FajrDateFormatting.timeString(previewAlarmTime))
                    .font(.system(size: 56, weight: .light, design: .default).monospacedDigit())
                    .foregroundStyle(FajrTheme.textPrimary)
                    .contentTransition(.numericText())

                if appState.alarmService.isAuthorized {
                    Label("Silent-Mode ready · \(offsetLabel)", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.sage)
                } else {
                    Text("Tomorrow · \(offsetLabel)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)

            // Timing pills
            VStack(spacing: 10) {
                Text("Timing")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FajrTheme.textTertiary)

                HStack(spacing: 8) {
                    ForEach(quickFajrOffsets, id: \.self) { offset in
                        let selected = appState.preferences.fajrAlarmOffsetMinutes == offset
                        Button {
                            HapticEngine.selection()
                            appState.preferences.fajrAlarmEnabled = true
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                appState.preferences.fajrAlarmOffsetMinutes = offset
                            }
                        } label: {
                            Text(offset == 0 ? "At Fajr" : (offset < 0 ? "\(abs(offset))m early" : "+\(offset)m"))
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(selected ? FajrTheme.onAccent : FajrTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? FajrTheme.accent : FajrTheme.surface)
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(selected ? Color.clear : FajrTheme.border, lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Tap-to-preview sound chips (clean 2x2 grid for all 4 alarm sounds)
            VStack(spacing: 10) {
                Text("Sound")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FajrTheme.textTertiary)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 8
                ) {
                    ForEach(AlarmTone.allCases) { tone in
                        let selected = appState.preferences.alarmTone == tone
                        let playing = appState.alarmService.previewingTone == tone
                        Button {
                            HapticEngine.selection()
                            appState.preferences.fajrAlarmEnabled = true
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                appState.preferences.alarmTone = tone
                            }
                            appState.alarmService.toggleTonePreview(tone)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: playing ? "waveform" : (selected ? "speaker.wave.2.fill" : "speaker.wave.1"))
                                    .font(.caption2.weight(.semibold))
                                Text(tone.displayName)
                                    .font(.subheadline.weight(selected ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 10)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? FajrTheme.accent.opacity(0.12) : FajrTheme.surface)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(selected ? FajrTheme.accent : FajrTheme.border, lineWidth: selected ? 1.25 : 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(tone.displayName)\(selected ? ", selected" : "")")
                    }
                }
            }
        }
    }

    // MARK: - Step 6: Opal-Style Prayer Focus Setup (Skippable)

    private var stepSixFocusShieldSetup: some View {
        let shield = appState.focusShieldService
        let summary = shield.selectionSummary
        let isPro = appState.subscriptionService.isPro

        return VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Quiet distractions at prayer time.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Start by pausing your #1 distracting app for 15 minutes when prayer starts. Checking off your prayer lifts it early.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            FocusShieldPreviewCard()

            // Clear Free vs. Pro tier pill right below the preview
            if !isPro {
                Button {
                    HapticEngine.light()
                    shieldPaywallPrompt = OnboardingPaywallPrompt(
                        headline: "Pause all apps & categories with Pro."
                    )
                } label: {
                    HStack(spacing: 8) {
                        Text("1 app free")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FajrTheme.sage)
                        Text("·")
                            .foregroundStyle(FajrTheme.textTertiary)
                        Text("All apps & categories with Pro")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FajrTheme.accent)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(FajrTheme.surface)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(FajrTheme.border, lineWidth: 0.75)
                    )
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }

            // Always-visible Pro limit notice when Free user tries picking All Apps or 2+ apps
            if let shieldLimitWarning, !isPro {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shieldLimitWarning)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Upgrade to FajrClub Pro") {
                        HapticEngine.light()
                        shieldPaywallPrompt = OnboardingPaywallPrompt(
                            headline: "Pause all apps & categories with Pro."
                        )
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FajrTheme.accent)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(FajrTheme.accent.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(FajrTheme.accent.opacity(0.35), lineWidth: 1)
                )
            }

            // Minimal progress status directly on canvas
            VStack(spacing: 6) {
                if shield.isAuthorized && !summary.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.sage)
                        Text("15-min prayer focus armed for \(summary.totalCount) \(summary.totalCount == 1 ? "app" : "items").")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.sage)
                    }
                    .frame(maxWidth: .infinity)
                } else if shield.isAuthorized {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.sage)
                        Text(isPro ? "Screen Time ready. Pick apps to pause below." : "Screen Time ready. Pick 1 free app below.")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.sage)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: - Step 7: Invite Friends (Skippable)

    private var stepSevenInviteFriends: some View {
        let userInitial = displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
            .map { String($0).uppercased() } ?? "Y"

        return VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Fajr is easier together.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Pick friends or family from Contacts to invite to your Fajr circle. You can always skip and do this later.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            // Floating Dawn Circle visual directly on canvas
            VStack(spacing: 24) {
                HStack(spacing: 18) {
                    VStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(FajrTheme.sage.opacity(0.14))
                                .frame(width: 56, height: 56)
                            Circle()
                                .stroke(FajrTheme.sage, lineWidth: 1.75)
                                .frame(width: 56, height: 56)
                            Text(userInitial)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(FajrTheme.sage)
                        }
                        Text("You")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FajrTheme.textPrimary)
                    }

                    ForEach(0..<3, id: \.self) { index in
                        let lit = index < invitedFriendsCount
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(lit ? FajrTheme.accent.opacity(0.14) : FajrTheme.surface)
                                    .frame(width: 56, height: 56)
                                if lit {
                                    Circle()
                                        .stroke(FajrTheme.accent, lineWidth: 1.5)
                                        .frame(width: 56, height: 56)
                                    Image(systemName: "checkmark")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(FajrTheme.accent)
                                } else {
                                    Circle()
                                        .stroke(FajrTheme.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                        .frame(width: 56, height: 56)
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
                .padding(.vertical, 16)

                HStack(spacing: 8) {
                    Image(systemName: "lock")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textTertiary)
                    Text("Only the contacts you choose open in Messages. Nothing is uploaded.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textTertiary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }

            if let contactInviteStatus {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.sage)
                    Text(contactInviteStatus)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.sage)
                }
                .frame(maxWidth: .infinity)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: - Step 8: Calm Ready Summary

    private var stepEightPlanSummary: some View {
        let nextFajrAlarm = appState.tomorrowSchedule.fajr.addingTimeInterval(
            Double(appState.preferences.fajrAlarmOffsetMinutes) * 60
        )
        let bedtime = FajrBedtimeCalculator.bedtime(
            forFajrAlarm: nextFajrAlarm,
            cycles: appState.preferences.sleepCycleGoal
        )
        let shield = appState.focusShieldService
        let offsetValue: String = {
            guard appState.preferences.fajrAlarmEnabled else { return "Off" }
            let m = appState.preferences.fajrAlarmOffsetMinutes
            if m == 0 { return "At Fajr" }
            return m < 0 ? "\(abs(m))m early" : "+\(m)m"
        }()
        let shieldValue: String = {
            if shield.isAuthorized && !shield.selectionSummary.isEmpty && shield.config.salahWindowEnabled {
                return "\(shield.config.salahWindowMinutes)m · \(shield.selectionSummary.totalCount) \(shield.selectionSummary.totalCount == 1 ? "app" : "items")"
            }
            return "Set up anytime"
        }()

        return VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 6) {
                Text("You're all set.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("\(appState.todaySchedule.location.cityName) · \(appState.todaySchedule.method.shortName)")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.top, 8)

            // Floating paired Dawn & Bedtime hero metrics directly on canvas
            HStack(spacing: 0) {
                VStack(spacing: 4) {
                    Text("Tomorrow's Fajr")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(nextFajrAlarm))
                        .font(.system(size: 32, weight: .light, design: .default).monospacedDigit())
                        .foregroundStyle(FajrTheme.accent)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(FajrTheme.separator)
                    .frame(width: 0.75, height: 42)

                VStack(spacing: 4) {
                    Text("Target Bedtime")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(FajrDateFormatting.timeString(bedtime))
                        .font(.system(size: 32, weight: .light, design: .default).monospacedDigit())
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 12)

            // Single clean summary list
            VStack(spacing: 0) {
                planRow(
                    icon: "alarm",
                    title: "Fajr Alarm",
                    value: appState.preferences.fajrAlarmEnabled
                        ? "\(appState.preferences.alarmTone.displayName) · \(offsetValue)"
                        : "Off"
                )
                FajrHairline(leadingInset: 46)
                planRow(
                    icon: "shield",
                    title: "Prayer Focus",
                    value: shieldValue
                )
                FajrHairline(leadingInset: 46)
                planRow(
                    icon: "sunrise",
                    title: "Fajr Last Call",
                    value: "\(appState.preferences.preSunriseLastCallMinutes)m before Sunrise"
                )
            }
            .fajrGroup()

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
                .foregroundStyle(FajrTheme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }

    private func planRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(FajrTheme.accent)
                .frame(width: 20)

            Text(title)
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textSecondary)

            Spacer()

            Text(value)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(FajrTheme.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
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
            if currentStep == 4 {
                if appState.alarmService.isAuthorized {
                    Button {
                        HapticEngine.light()
                        advanceStep()
                    } label: {
                        Text("Continue")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())

                    Button {
                        runFiveSecondTestAlarm()
                    } label: {
                        if let remaining = appState.alarmService.testAlarmCountdownRemaining {
                            Text("Ringing in \(remaining)s...")
                                .font(.footnote.weight(.medium).monospacedDigit())
                                .foregroundStyle(FajrTheme.accent)
                        } else {
                            Text("Test Alarm (5s)")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                    }
                    .padding(.top, 2)
                } else {
                    Button {
                        HapticEngine.light()
                        appState.preferences.fajrAlarmEnabled = true
                        Task {
                            let granted = await appState.alarmService.requestAuthorization()
                            if granted {
                                await appState.syncAlarms()
                            }
                        }
                    } label: {
                        Text("Allow Silent-Mode Alarms")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        appState.preferences.fajrAlarmEnabled = false
                        advanceStep()
                    } label: {
                        Text("Skip alarm for now")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    .padding(.top, 2)
                }
            } else if currentStep == 5 {
                if shieldConfigured {
                    Button {
                        HapticEngine.light()
                        advanceStep()
                    } label: {
                        Text("Continue")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())

                    Button {
                        HapticEngine.light()
                        shieldLimitWarning = nil
                        draftShieldSelection = shield.selection
                        showShieldPicker = true
                    } label: {
                        Text(appState.subscriptionService.isPro ? "Change paused apps" : "Change paused app (1 free)")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    .padding(.top, 2)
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
                        Text("Enable Prayer Focus")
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
                        shieldLimitWarning = nil
                        draftShieldSelection = shield.selection
                        showShieldPicker = true
                    } label: {
                        Text(appState.subscriptionService.isPro ? "Pick Apps to Pause" : "Pick 1 Free App")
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
            }
        }
    }

    private func runFiveSecondTestAlarm() {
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

private struct OnboardingPaywallPrompt: Identifiable {
    let id = UUID()
    let headline: String
}

/// Standalone floating obsidian preview illustrating how a paused app appears
/// during a 15-minute Salah Focus Window (zero nested card borders).
private struct FocusShieldPreviewCard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let obsidian = Color(red: 0.055, green: 0.055, blue: 0.065)
        let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
        let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
        let muted = Color(red: 0.647, green: 0.631, blue: 0.604)

        VStack(spacing: 20) {
            HStack {
                Text("Salah Focus")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(muted)
                Spacer()
                Text("15 min")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(copper)
            }

            VStack(spacing: 12) {
                Image(systemName: "moon")
                    .font(.title.weight(.light))
                    .foregroundStyle(copper)

                VStack(spacing: 5) {
                    Text("Time for Salah")
                        .font(.system(.title3, design: .serif, weight: .semibold))
                        .foregroundStyle(ink)
                    Text("Distracting apps stay paused until you pray.")
                        .font(.footnote)
                        .foregroundStyle(muted)
                        .multilineTextAlignment(.center)
                }

                Text("Stay Focused")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(obsidian)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 9)
                    .background(Capsule(style: .continuous).fill(copper))
                    .padding(.top, 4)
            }
            .padding(.vertical, 10)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(obsidian)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.12 : 0.06), lineWidth: 0.75)
        )
        .shadow(
            color: colorScheme == .light ? Color.black.opacity(0.12) : .clear,
            radius: 18,
            x: 0,
            y: 8
        )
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
