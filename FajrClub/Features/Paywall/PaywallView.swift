import SwiftUI

/// Guideline 3.1.2(c) compliant Anti-Pay-to-Pray Paywall with StoreKit 2 pricing,
/// MSA/Creator typed affiliate_code field, Restore Purchases, Continue Free,
/// and clickable Privacy Policy & Terms of Use (EULA) links.
public struct PaywallView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public let headline: String

    @State private var selectedPlanID: String = AppConstants.Products.annualID
    @State private var affiliateInput: String = ""

    public init(headline: String = "Wake up for Fajr. Lock in for Ramadan.") {
        self.headline = headline
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FajrDawnCanvas()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        headerSection
                        antiPayToPrayCard
                        planSelectorSection
                        affiliateCodeCard
                        ctaSection
                        legalComplianceFooter
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Continue Free") {
                        dismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FajrTheme.textSecondary)
                }
            }
            .task {
                await appState.subscriptionService.loadProductsAndEntitlements()
                if let applied = appState.subscriptionService.appliedAffiliate {
                    affiliateInput = applied.code
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var headerSection: some View {
        VStack(spacing: 10) {
            FajrStatusPill("FajrClub Pro", systemImage: "sparkles", tint: FajrTheme.horizonGold)
            Text(headline)
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(FajrTheme.textPrimary)
                .multilineTextAlignment(.center)
            Text("Zero ads. Zero location tracking. Prayer times, Qibla, and basic Silent-Mode Fajr alarm stay free forever.")
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var antiPayToPrayCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ANTI-PAY-TO-PRAY TRANSPARENCY")
                .font(.caption2.weight(.bold))
                .foregroundStyle(FajrTheme.emerald)

            comparisonRow(feature: "Local Prayer Times, Qibla & Basic Fajr Alarm", free: true, pro: true)
            comparisonRow(feature: "Join 1 MSA / Friend Club & Shield 1 App", free: true, pro: true)
            comparisonRow(feature: "Pro Wake Missions (Dhikr, Wudu, Barcode, Math)", free: false, pro: true)
            comparisonRow(feature: "Suhoor, Tahajjud, 5-Prayer Alarms & 30s Failsafe", free: false, pro: true)
            comparisonRow(feature: "Unlimited Focus Shield Apps + Partner Lock Code", free: false, pro: true)
            comparisonRow(feature: "Dynamic Island Live Activities & Weekly Streak Freeze", free: false, pro: true)
            comparisonRow(feature: "Create & Join Unlimited MSA Streak Clubs", free: false, pro: true)
        }
        .padding(16)
        .fajrCard()
    }

    private func comparisonRow(feature: String, free: Bool, pro: Bool) -> some View {
        HStack(spacing: 10) {
            Text(feature)
                .font(.caption)
                .foregroundStyle(FajrTheme.textPrimary)
            Spacer()
            Text(free ? "Free" : "—")
                .font(.caption2.weight(.bold))
                .foregroundStyle(free ? FajrTheme.emerald : FajrTheme.textMuted)
                .frame(width: 34)
            Image(systemName: pro ? "checkmark.circle.fill" : "minus")
                .font(.caption)
                .foregroundStyle(FajrTheme.horizonGold)
                .frame(width: 24)
        }
    }

    private var planSelectorSection: some View {
        VStack(spacing: 10) {
            ForEach(appState.subscriptionService.plans) { plan in
                let selected = selectedPlanID == plan.id
                Button {
                    HapticEngine.selection()
                    selectedPlanID = plan.id
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                if let badge = plan.badge {
                                    Text(badge)
                                        .font(.system(size: 10, weight: .heavy))
                                        .foregroundStyle(FajrTheme.obsidian)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(selected ? FajrTheme.horizonGold : FajrTheme.horizonGoldSoft.opacity(0.85))
                                        .clipShape(Capsule())
                                }
                                Text(plan.title)
                                    .font(.headline)
                                    .foregroundStyle(FajrTheme.textPrimary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                if let discounted = plan.discountedDisplayPrice {
                                    Text(plan.displayPrice)
                                        .font(.caption)
                                        .strikethrough()
                                        .foregroundStyle(FajrTheme.textMuted)
                                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                                        Text(discounted)
                                            .font(.system(.title3, design: .rounded, weight: .bold))
                                            .foregroundStyle(FajrTheme.emerald)
                                        Text(plan.billingPeriodLabel)
                                            .font(.caption2)
                                            .foregroundStyle(FajrTheme.textSecondary)
                                    }
                                } else {
                                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                                        Text(plan.displayPrice)
                                            .font(.system(.title3, design: .rounded, weight: .bold))
                                            .foregroundStyle(FajrTheme.horizonGold)
                                        Text(plan.billingPeriodLabel)
                                            .font(.caption2)
                                            .foregroundStyle(FajrTheme.textSecondary)
                                    }
                                }
                            }
                        }

                        Text(plan.detailNote)
                            .font(.caption2)
                            .foregroundStyle(FajrTheme.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(16)
                    .fajrCard(
                        elevated: selected,
                        accentBorder: selected ? FajrTheme.horizonGold : nil
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var affiliateCodeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MSA / CREATOR PARTNER CODE (20% IFTAR FUND SHARE)")
                .font(.caption2.weight(.bold))
                .foregroundStyle(FajrTheme.textMuted)

            HStack(spacing: 8) {
                TextField("e.g. UNCMSA, NCSU27, MCC27", text: $affiliateInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced, weight: .bold))
                    .padding(11)
                    .background(FajrTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(FajrTheme.textPrimary)

                Button("Apply") {
                    Task {
                        _ = await appState.subscriptionService.applyAffiliateCode(affiliateInput) { code in
                            await appState.clubService.validateAffiliateCode(code)
                        }
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.obsidian)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(FajrTheme.emerald)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if let partner = appState.subscriptionService.appliedAffiliate {
                HStack {
                    Label("\(partner.code) active • 20% donated to \(partner.partnerName)", systemImage: "checkmark.seal.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FajrTheme.emerald)
                    Spacer()
                    Button("Remove") {
                        appState.subscriptionService.clearAffiliateCode()
                        affiliateInput = ""
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
                }
            }
        }
        .padding(14)
        .fajrCard()
    }

    private var ctaSection: some View {
        VStack(spacing: 10) {
            let selectedPlan = appState.subscriptionService.plans.first { $0.id == selectedPlanID }
            Button {
                Task {
                    let success = await appState.subscriptionService.purchase(planID: selectedPlanID)
                    if success {
                        dismiss()
                    }
                }
            } label: {
                if appState.subscriptionService.isLoading {
                    ProgressView().tint(FajrTheme.obsidian)
                } else if selectedPlan?.hasSevenDayTrial == true {
                    Text("Start 7-Day Free Trial — Then \(selectedPlan?.displayPrice ?? "") \(selectedPlan?.billingPeriodLabel ?? "")")
                } else {
                    Text("Continue — \(selectedPlan?.displayPrice ?? "") \(selectedPlan?.billingPeriodLabel ?? "")")
                }
            }
            .buttonStyle(FajrPrimaryButtonStyle())
            .disabled(appState.subscriptionService.isLoading)

            if let status = appState.subscriptionService.statusMessage {
                Text(status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.horizonGoldSoft)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 18) {
                Button("Restore Purchases") {
                    Task {
                        let restored = await appState.subscriptionService.restorePurchases()
                        if restored { dismiss() }
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(FajrTheme.textSecondary)

                Button("Continue Free") {
                    dismiss()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(FajrTheme.textMuted)
            }
            .padding(.top, 2)
        }
    }

    private var legalComplianceFooter: some View {
        VStack(spacing: 8) {
            Text("Payment is charged to your Apple ID account at confirmation of purchase (or at the end of the 7-day free trial for Annual). Subscriptions automatically renew unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in iOS Settings → Apple Account → Subscriptions.")
                .font(.caption2)
                .foregroundStyle(FajrTheme.textMuted)
                .multilineTextAlignment(.center)

            HStack(spacing: 16) {
                Link("Privacy Policy", destination: AppConstants.Legal.privacyPolicyURL)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.horizonGold)

                Text("•")
                    .foregroundStyle(FajrTheme.textMuted)

                Link("Terms of Use (EULA)", destination: AppConstants.Legal.termsOfUseURL)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.horizonGold)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 12)
    }
}
