import SwiftUI

/// Guideline 3.1.2(c) compliant Paywall with StoreKit 2 pricing, partner code support,
/// Restore Purchases, and clickable Privacy Policy & Terms of Use links.
public struct PaywallView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public let headline: String

    @State private var selectedPlanID: String = AppConstants.Products.annualID
    @State private var affiliateInput: String = ""

    private let proBenefits: [(String, String)] = [
        ("Dhikr, Wudu, Barcode, and Math wake missions", "book.closed"),
        ("Suhoor, Tahajjud, 5-prayer alarms, and 30s re-ring", "alarm"),
        ("Unlimited Focus Shield apps and Partner Lock", "shield"),
        ("Lock Screen Live Activities and Weekly Streak Freeze", "dock.rectangle"),
        ("Join and create multiple Fajr clubs (1 free)", "person.2")
    ]

    public init(headline: String = "Protect every Fajr.") {
        self.headline = headline
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FajrDawnCanvas()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        headerSection
                        benefitsSection
                        planSelectorSection
                        partnerCodeSection
                        ctaSection
                        legalFooter
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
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
            .task {
                await appState.subscriptionService.loadProductsAndEntitlements()
                if let applied = appState.subscriptionService.appliedAffiliate {
                    affiliateInput = applied.code
                }
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("FajrClub Pro")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FajrTheme.accent)

            Text(headline)
                .font(FajrType.editorialLarge)
                .foregroundStyle(FajrTheme.textPrimary)

            Text("Prayer times, Qibla, and basic Silent-Mode Fajr alarms stay free forever with zero ads.")
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textSecondary)
        }
    }

    private var benefitsSection: some View {
        VStack(spacing: 0) {
            ForEach(Array(proBenefits.enumerated()), id: \.offset) { index, item in
                HStack(spacing: 12) {
                    Image(systemName: item.1)
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.accent)
                        .frame(width: 22)
                    Text(item.0)
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                if index < proBenefits.count - 1 {
                    FajrHairline(leadingInset: 50)
                }
            }
        }
        .fajrGroup()
    }

    private var planSelectorSection: some View {
        VStack(spacing: 10) {
            ForEach(appState.subscriptionService.plans) { plan in
                let selected = selectedPlanID == plan.id
                Button {
                    HapticEngine.selection()
                    selectedPlanID = plan.id
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title3.weight(.light))
                            .foregroundStyle(selected ? FajrTheme.accent : FajrTheme.textTertiary)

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

                        Spacer()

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
                    .fajrGroup(highlightBorder: selected ? FajrTheme.accent : nil)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var partnerCodeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FajrSectionTitle("MSA or Creator Code", trailing: "Optional")

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TextField("Enter code (e.g. UNCMSA)", text: $affiliateInput)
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
        }
    }

    private var ctaSection: some View {
        let selectedPlan = appState.subscriptionService.plans.first { $0.id == selectedPlanID }
        return VStack(spacing: 10) {
            Button {
                Task {
                    let success = await appState.subscriptionService.purchase(planID: selectedPlanID)
                    if success {
                        dismiss()
                    }
                }
            } label: {
                if appState.subscriptionService.isLoading {
                    ProgressView().tint(FajrTheme.onAccent)
                } else if selectedPlan?.hasSevenDayTrial == true {
                    Text("Start 7-Day Free Trial")
                } else {
                    Text("Continue")
                }
            }
            .buttonStyle(FajrPrimaryButtonStyle())
            .disabled(appState.subscriptionService.isLoading)

            if let selectedPlan {
                Text(
                    selectedPlan.hasSevenDayTrial
                        ? "Then \(selectedPlan.displayPrice) \(selectedPlan.billingPeriodLabel). Cancel anytime."
                        : "\(selectedPlan.displayPrice) \(selectedPlan.billingPeriodLabel)."
                )
                .font(.footnote.monospacedDigit())
                .foregroundStyle(FajrTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
            }

            if let status = appState.subscriptionService.statusMessage {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.accent)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            Button("Restore Purchases") {
                Task {
                    let restored = await appState.subscriptionService.restorePurchases()
                    if restored { dismiss() }
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(FajrTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
        }
    }

    private var legalFooter: some View {
        VStack(spacing: 8) {
            Text("Payment is charged to your Apple Account at confirmation of purchase or at the end of the 7-day free trial. Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period in Settings.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textTertiary)
                .multilineTextAlignment(.center)

            HStack(spacing: 16) {
                Link("Privacy Policy", destination: AppConstants.Legal.privacyPolicyURL)
                Text("·").foregroundStyle(FajrTheme.textTertiary)
                Link("Terms of Use", destination: AppConstants.Legal.termsOfUseURL)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(FajrTheme.accent)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 12)
    }
}
