import SwiftUI

/// Guideline 3.1.2(c) compliant Upgrade screen with rich Pro perks, Free vs. Pro comparison,
/// StoreKit 2 pricing, collapsible MSA/creator code support, Restore Purchases, and legal links.
public struct PaywallView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public let headline: String
    public let isEmbeddedInOnboarding: Bool
    public let onContinueFree: (() -> Void)?

    @State private var selectedPlanID: String = AppConstants.Products.annualID
    @State private var affiliateInput: String = ""
    @State private var showPartnerCodeInput = false

    private struct ProPerk: Identifiable {
        let id: String
        let icon: String
        let title: String
        let subtitle: String
    }

    private struct TierComparisonRow: Identifiable {
        let id: String
        let feature: String
        let freeLabel: String?
        let proLabel: String?
        let freeIncluded: Bool
        let proIncluded: Bool
    }

    private let proPerks: [ProPerk] = [
        ProPerk(
            id: "shield",
            icon: "shield.lefthalf.filled",
            title: "Unlimited Focus Shield",
            subtitle: "Pause all apps, social categories, and sites during prayer (1 app is free)"
        ),
        ProPerk(
            id: "missions",
            icon: "alarm.waves.left.and.right",
            title: "4 Un-Snoozeable Wake Missions",
            subtitle: "Morning Dhikr, Wudu Check-In, Barcode Scan, and Math plus 30s Failsafe"
        ),
        ProPerk(
            id: "alarms",
            icon: "moon.stars",
            title: "Suhoor, Tahajjud & 5-Prayer Alarms",
            subtitle: "Full Silent-Mode alarms for Ramadan Suhoor, Qiyam, and every Salah"
        ),
        ProPerk(
            id: "circles",
            icon: "person.2.fill",
            title: "Unlimited Circles & Streak Freeze",
            subtitle: "Join or create multiple Fajr circles (1 free) plus 1 weekly Streak Freeze"
        ),
        ProPerk(
            id: "live",
            icon: "dock.rectangle",
            title: "Live Activities & Partner Lock",
            subtitle: "Lock Screen prayer countdown and rotating friend Focus Shield unlock"
        )
    ]

    private let comparisonRows: [TierComparisonRow] = [
        TierComparisonRow(id: "times", feature: "Prayer times, Qibla & streaks", freeLabel: nil, proLabel: nil, freeIncluded: true, proIncluded: true),
        TierComparisonRow(id: "fajr", feature: "Silent-Mode Fajr alarm", freeLabel: nil, proLabel: nil, freeIncluded: true, proIncluded: true),
        TierComparisonRow(id: "apps", feature: "Focus Shield apps", freeLabel: "1 app", proLabel: "Unlimited", freeIncluded: true, proIncluded: true),
        TierComparisonRow(id: "clubs", feature: "Fajr Circles", freeLabel: "1 circle", proLabel: "Unlimited", freeIncluded: true, proIncluded: true),
        TierComparisonRow(id: "missions", feature: "Wake Missions & Failsafe", freeLabel: "Tap Awake", proLabel: "All 4 + 30s", freeIncluded: true, proIncluded: true),
        TierComparisonRow(id: "extras", feature: "Live Activities & Streak Freeze", freeLabel: nil, proLabel: nil, freeIncluded: false, proIncluded: true)
    ]

    public init(
        headline: String = "Never miss Fajr again.",
        isEmbeddedInOnboarding: Bool = false,
        onContinueFree: (() -> Void)? = nil
    ) {
        self.headline = headline
        self.isEmbeddedInOnboarding = isEmbeddedInOnboarding
        self.onContinueFree = onContinueFree
    }

    public var body: some View {
        Group {
            if isEmbeddedInOnboarding {
                paywallContent
            } else {
                NavigationStack {
                    paywallContent
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Not Now") {
                                    dismiss()
                                }
                                .font(.subheadline)
                                .foregroundStyle(FajrTheme.textSecondary)
                            }
                        }
                }
            }
        }
        .task {
            await appState.subscriptionService.loadProductsAndEntitlements()
            if let applied = appState.subscriptionService.appliedAffiliate {
                affiliateInput = applied.code
                showPartnerCodeInput = true
            }
        }
    }

    private var paywallContent: some View {
        ZStack {
            FajrDawnCanvas()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        headerSection
                        perksSection
                        if let trialPlan = selectedPlanOption, trialPlan.hasSevenDayTrial {
                            trialTimelineSection(plan: trialPlan)
                        }
                        comparisonSection
                        planSelectorSection
                        partnerCodeSection
                        legalFooter
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, isEmbeddedInOnboarding ? 6 : 8)
                    .padding(.bottom, 24)
                }

                pinnedCTAFooter
            }
        }
    }

    // MARK: - Editorial Hero

    private var headerSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(FajrTheme.accent.opacity(0.14))
                    .frame(width: 56, height: 56)
                Circle()
                    .stroke(FajrTheme.accent.opacity(0.45), lineWidth: 1.25)
                    .frame(width: 56, height: 56)
                Image(systemName: "sunrise.fill")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(FajrTheme.accent)
            }
            .padding(.top, 4)

            FajrQuietBadge("FajrClub Pro", tint: FajrTheme.accent)

            Text(headline)
                .font(FajrType.editorialLarge)
                .foregroundStyle(FajrTheme.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("Try every Pro feature free for 7 days. Prayer times, Qibla, 1 paused app, and 1 circle stay free forever.")
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Perks Showcase

    private var perksSection: some View {
        VStack(spacing: 0) {
            ForEach(Array(proPerks.enumerated()), id: \.element.id) { index, perk in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: perk.icon)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.accent)
                        .frame(width: 34, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(FajrTheme.accent.opacity(0.12))
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(perk.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(perk.subtitle)
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                if index < proPerks.count - 1 {
                    FajrHairline(leadingInset: 64)
                }
            }
        }
        .fajrGroup()
    }

    // MARK: - 7-Day Trial Transparency Timeline

    private var selectedPlanOption: PaywallPlanOption? {
        appState.subscriptionService.plans.first { $0.id == selectedPlanID }
    }

    private func trialTimelineSection(plan: PaywallPlanOption) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FajrSectionTitle("How Your 7-Day Free Trial Works")

            VStack(alignment: .leading, spacing: 0) {
                trialStepRow(
                    icon: "lock.open.fill",
                    tint: FajrTheme.accent,
                    title: "Today · Instant Full Access",
                    subtitle: "Every wake mission, unlimited Focus Shield apps, and Ramadan alarms unlock now. $0 charged today.",
                    showConnectorBelow: true
                )
                trialStepRow(
                    icon: "bell.badge.fill",
                    tint: FajrTheme.accent,
                    title: "Day 5 · Trial Reminder",
                    subtitle: "We'll send you a local reminder 2 days before your trial ends so you are never surprised.",
                    showConnectorBelow: true
                )
                trialStepRow(
                    icon: "checkmark.seal.fill",
                    tint: FajrTheme.sage,
                    title: "Day 7 · Trial Ends",
                    subtitle: "Your plan renews at \(plan.displayPrice) \(plan.billingPeriodLabel) unless canceled in Settings.",
                    showConnectorBelow: false
                )
            }
            .padding(16)
            .fajrGroup()
        }
    }

    private func trialStepRow(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        showConnectorBelow: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.14))
                        .frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint)
                }

                if showConnectorBelow {
                    Rectangle()
                        .fill(FajrTheme.separator)
                        .frame(width: 1.5, height: 34)
                        .padding(.vertical, 3)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FajrTheme.textPrimary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, showConnectorBelow ? 14 : 0)

            Spacer(minLength: 0)
        }
    }

    // MARK: - Free vs. Pro Comparison

    private var comparisonSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FajrSectionTitle("Free vs. Pro")

            VStack(spacing: 0) {
                HStack {
                    Text("Feature")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FajrTheme.textTertiary)
                    Spacer()
                    Text("Free")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FajrTheme.textTertiary)
                        .frame(width: 68, alignment: .center)
                    Text("Pro")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                        .frame(width: 76, alignment: .center)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)

                FajrHairline()

                ForEach(Array(comparisonRows.enumerated()), id: \.element.id) { index, row in
                    HStack(spacing: 6) {
                        Text(row.feature)
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textPrimary)
                            .lineLimit(2)

                        Spacer(minLength: 4)

                        comparisonCell(label: row.freeLabel, included: row.freeIncluded, isProColumn: false)
                            .frame(width: 68, alignment: .center)

                        comparisonCell(label: row.proLabel, included: row.proIncluded, isProColumn: true)
                            .frame(width: 76, alignment: .center)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)

                    if index < comparisonRows.count - 1 {
                        FajrHairline(leadingInset: 16)
                    }
                }
            }
            .fajrGroup()
        }
    }

    @ViewBuilder
    private func comparisonCell(label: String?, included: Bool, isProColumn: Bool) -> some View {
        if let label {
            Text(label)
                .font(.caption.weight(isProColumn ? .semibold : .regular))
                .foregroundStyle(isProColumn ? FajrTheme.accent : FajrTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        } else if included {
            Image(systemName: "checkmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isProColumn ? FajrTheme.sage : FajrTheme.textTertiary)
        } else {
            Image(systemName: "minus")
                .font(.caption2)
                .foregroundStyle(FajrTheme.textTertiary.opacity(0.6))
        }
    }

    // MARK: - Plan Selector

    private var planSelectorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FajrSectionTitle("Choose Your Plan")

            ForEach(appState.subscriptionService.plans) { plan in
                let selected = selectedPlanID == plan.id
                Button {
                    HapticEngine.selection()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        selectedPlanID = plan.id
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title3.weight(.light))
                            .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.borderStrong)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(plan.title)
                                    .font(.headline)
                                    .foregroundStyle(FajrTheme.textPrimary)
                                if let badge = plan.badge {
                                    FajrQuietBadge(badge, tint: FajrTheme.accent)
                                }
                            }
                            Text(plan.detailNote)
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                                .multilineTextAlignment(.leading)
                        }

                        Spacer(minLength: 8)

                        VStack(alignment: .trailing, spacing: 1) {
                            Text(plan.displayPrice)
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(FajrTheme.textPrimary)
                            Text(plan.billingPeriodLabel)
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(selected ? FajrTheme.accent.opacity(0.08) : FajrTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(selected ? FajrTheme.accent : FajrTheme.border, lineWidth: selected ? 1.5 : 0.75)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Discreet Collapsible MSA / Creator Partner Code

    private var partnerCodeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showPartnerCodeInput {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        TextField("MSA or creator code (e.g. UNCMSA)", text: $affiliateInput)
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
                                _ = await appState.subscriptionService.applyAffiliateCode(affiliateInput) { code in
                                    await appState.clubService.validateAffiliateCode(code)
                                }
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                        .padding(.horizontal, 6)
                    }

                    if let partner = appState.subscriptionService.appliedAffiliate {
                        HStack {
                            Text(
                                partner.partnerType == "creator"
                                    ? "\(partner.code) active · 20% supports \(partner.partnerName)"
                                    : "\(partner.code) active · 20% donated to \(partner.partnerName)"
                            )
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.sage)
                            Spacer()
                            Button("Remove") {
                                appState.subscriptionService.clearAffiliateCode()
                                affiliateInput = ""
                            }
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                        }
                    }
                }
                .padding(14)
                .fajrGroup()
            } else {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showPartnerCodeInput = true
                    }
                } label: {
                    Text("Have an MSA or creator code? 20% goes to them.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Pinned Bottom CTA Bar

    private var pinnedCTAFooter: some View {
        let selectedPlan = appState.subscriptionService.plans.first { $0.id == selectedPlanID }
        return VStack(spacing: 8) {
            FajrHairline()

            VStack(spacing: 8) {
                Button {
                    Task {
                        let success = await appState.subscriptionService.purchase(planID: selectedPlanID)
                        if success {
                            if let plan = selectedPlan, plan.hasSevenDayTrial {
                                await appState.notificationService.scheduleTrialDayFiveReminder(
                                    renewalPrice: plan.displayPrice,
                                    billingPeriod: plan.billingPeriodLabel
                                )
                            }
                            if let onContinueFree {
                                onContinueFree()
                            } else {
                                dismiss()
                            }
                        }
                    }
                } label: {
                    if appState.subscriptionService.isLoading {
                        ProgressView().tint(FajrTheme.onAccent)
                    } else if selectedPlan?.hasSevenDayTrial == true {
                        Text("Start 7-Day Free Trial")
                    } else {
                        Text("Upgrade to Pro")
                    }
                }
                .buttonStyle(FajrPrimaryButtonStyle())
                .disabled(appState.subscriptionService.isLoading)

                if let selectedPlan {
                    Text(
                        selectedPlan.hasSevenDayTrial
                            ? "7 days free, then \(selectedPlan.displayPrice) \(selectedPlan.billingPeriodLabel). Cancel anytime."
                            : "\(selectedPlan.displayPrice) \(selectedPlan.billingPeriodLabel). Cancel anytime."
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(FajrTheme.textSecondary)
                    .multilineTextAlignment(.center)
                }

                if let status = appState.subscriptionService.statusMessage {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(FajrTheme.accent)
                        .multilineTextAlignment(.center)
                }

                if isEmbeddedInOnboarding, let onContinueFree {
                    Button {
                        HapticEngine.light()
                        onContinueFree()
                    } label: {
                        Text("Continue with Free")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background(FajrTheme.canvas)
    }

    // MARK: - Legal & Restore Footer

    private var legalFooter: some View {
        VStack(spacing: 10) {
            Button("Restore Purchases") {
                Task {
                    let restored = await appState.subscriptionService.restorePurchases()
                    if restored {
                        if let onContinueFree {
                            onContinueFree()
                        } else {
                            dismiss()
                        }
                    }
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(FajrTheme.textSecondary)

            Text("Payment is charged to your Apple Account at confirmation of purchase or at the end of the 7-day free trial. Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period in Settings.")
                .font(.caption2)
                .foregroundStyle(FajrTheme.textTertiary)
                .multilineTextAlignment(.center)

            HStack(spacing: 14) {
                Link("Privacy Policy", destination: AppConstants.Legal.privacyPolicyURL)
                Text("·").foregroundStyle(FajrTheme.textTertiary)
                Link("Terms of Use", destination: AppConstants.Legal.termsOfUseURL)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(FajrTheme.accent)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 4)
    }
}
