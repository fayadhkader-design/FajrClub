import Foundation
import Observation
import StoreKit

public struct AffiliatePartner: Codable, Hashable, Sendable, Identifiable {
    public var id: String { code }
    public let code: String
    public let partnerName: String
    public let partnerType: String
    public let discountPercent: Int
    public let iftarSharePercent: Int

    public init(
        code: String,
        partnerName: String,
        partnerType: String,
        discountPercent: Int = 0,
        iftarSharePercent: Int = 20
    ) {
        self.code = code
        self.partnerName = partnerName
        self.partnerType = partnerType
        self.discountPercent = discountPercent
        self.iftarSharePercent = iftarSharePercent
    }

    public static let knownPartners: [String: AffiliatePartner] = [
        "UNCMSA": AffiliatePartner(code: "UNCMSA", partnerName: "UNC Chapel Hill MSA", partnerType: "msa"),
        "NCSU27": AffiliatePartner(code: "NCSU27", partnerName: "NC State MSA", partnerType: "msa"),
        "DUKE27": AffiliatePartner(code: "DUKE27", partnerName: "Duke University MSA", partnerType: "msa"),
        "UNCC27": AffiliatePartner(code: "UNCC27", partnerName: "UNC Charlotte MSA", partnerType: "msa"),
        "MCC27": AffiliatePartner(code: "MCC27", partnerName: "Muslim Community Center Charlotte", partnerType: "masjid"),
        "DEMO27": AffiliatePartner(code: "DEMO27", partnerName: "FajrClub Pilot Partner", partnerType: "msa")
    ]
}

public struct PaywallPlanOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let badge: String?
    public let displayPrice: String
    public let discountedDisplayPrice: String?
    public let billingPeriodLabel: String
    public let detailNote: String
    public let hasSevenDayTrial: Bool

    public init(
        id: String,
        title: String,
        badge: String?,
        displayPrice: String,
        discountedDisplayPrice: String?,
        billingPeriodLabel: String,
        detailNote: String,
        hasSevenDayTrial: Bool
    ) {
        self.id = id
        self.title = title
        self.badge = badge
        self.displayPrice = displayPrice
        self.discountedDisplayPrice = discountedDisplayPrice
        self.billingPeriodLabel = billingPeriodLabel
        self.detailNote = detailNote
        self.hasSevenDayTrial = hasSevenDayTrial
    }
}

public enum AffiliateCodeNormalizer {
    public static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber }
    }
}

@MainActor
public protocol SubscriptionServicing: AnyObject {
    var isPro: Bool { get }
    var isLoading: Bool { get }
    var activeProductID: String? { get }
    var appliedAffiliate: AffiliatePartner? { get }
    var statusMessage: String? { get }
    var plans: [PaywallPlanOption] { get }
    func loadProductsAndEntitlements() async
    func purchase(planID: String) async -> Bool
    func restorePurchases() async -> Bool
    func applyAffiliateCode(_ rawCode: String, remoteValidator: ((String) async -> AffiliatePartner?)?) async -> Bool
    func clearAffiliateCode()
}

/// Native StoreKit 2 subscription service with a clean RevenueCat / Superwall attribution seam.
/// Compiles and runs 100% locally with `FajrClub.storekit` even before RevenueCat/Superwall keys are added.
@MainActor
@Observable
public final class StoreKitSubscriptionService: SubscriptionServicing {
    public private(set) var isPro: Bool = false
    public private(set) var isLoading: Bool = false
    public private(set) var activeProductID: String?
    public private(set) var appliedAffiliate: AffiliatePartner?
    public private(set) var statusMessage: String?
    public private(set) var storeProducts: [String: Product] = [:]
    public private(set) var isAnnualIntroOfferEligible: Bool = true
    public var onVerifiedProTransaction: ((String, UInt64, String) -> Void)?

    private let affiliateStorageKey = "fajrclub.subscription.affiliatePartner"
    private var updatesTask: Task<Void, Never>?
    private var lastVerifiedTransaction: (productID: String, originalID: UInt64, environment: String)?

    public var isRevenueCatConfigured: Bool {
        AppConstants.RuntimeConfig.revenueCatPublicKey != nil
    }

    public var isSuperwallConfigured: Bool {
        AppConstants.RuntimeConfig.superwallPublicKey != nil
    }

    public init() {
        loadSavedAffiliate()
        updatesTask = listenForTransactionUpdates()
    }

    public var plans: [PaywallPlanOption] {
        let annualProduct = storeProducts[AppConstants.Products.annualID]
        let weeklyProduct = storeProducts[AppConstants.Products.weeklyID]
        let lifetimeProduct = storeProducts[AppConstants.Products.lifetimeID]

        let annualPrice = annualProduct?.displayPrice ?? "$29.99"
        let weeklyPrice = weeklyProduct?.displayPrice ?? "$3.99"
        let lifetimePrice = lifetimeProduct?.displayPrice ?? "$59.99"

        let affiliateSuffix: String = {
            guard let partner = appliedAffiliate else { return "" }
            if partner.partnerType == "creator" {
                return " \(partner.iftarSharePercent)% of net proceeds support \(partner.partnerName)."
            }
            return " \(partner.iftarSharePercent)% of net proceeds donated to \(partner.partnerName)'s Ramadan Iftar fund."
        }()

        let annualBadge: String = {
            if let partner = appliedAffiliate {
                if partner.partnerType == "creator" {
                    return isAnnualIntroOfferEligible ? "7-Day Free Trial · Partner" : "20% Partner Support"
                }
                return isAnnualIntroOfferEligible ? "7-Day Free Trial · 20% to MSA" : "20% to MSA Iftar Fund"
            }
            return isAnnualIntroOfferEligible ? "7-Day Free Trial" : "Best Value"
        }()

        let annualDetail: String = {
            if isAnnualIntroOfferEligible {
                return "Free for 7 days, then \(annualPrice) per year.\(affiliateSuffix)"
            }
            return "Billed \(annualPrice) per year.\(affiliateSuffix)"
        }()

        return [
            PaywallPlanOption(
                id: AppConstants.Products.annualID,
                title: "Annual",
                badge: annualBadge,
                displayPrice: annualPrice,
                discountedDisplayPrice: nil,
                billingPeriodLabel: "/ year",
                detailNote: annualDetail,
                hasSevenDayTrial: isAnnualIntroOfferEligible
            ),
            PaywallPlanOption(
                id: AppConstants.Products.weeklyID,
                title: "Weekly",
                badge: nil,
                displayPrice: weeklyPrice,
                discountedDisplayPrice: nil,
                billingPeriodLabel: "/ week",
                detailNote: "Flexible week-to-week access. Cancel anytime.\(affiliateSuffix)",
                hasSevenDayTrial: false
            ),
            PaywallPlanOption(
                id: AppConstants.Products.lifetimeID,
                title: "Lifetime",
                badge: "One-Time",
                displayPrice: lifetimePrice,
                discountedDisplayPrice: nil,
                billingPeriodLabel: "once",
                detailNote: "Pay once for permanent Pro access.\(affiliateSuffix)",
                hasSevenDayTrial: false
            )
        ]
    }

    public func loadProductsAndEntitlements() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let loaded = try await Product.products(for: AppConstants.Products.allProductIDs)
            var map: [String: Product] = [:]
            for product in loaded {
                map[product.id] = product
            }
            storeProducts = map
            if let annual = map[AppConstants.Products.annualID],
               let subscription = annual.subscription {
                isAnnualIntroOfferEligible = await subscription.isEligibleForIntroOffer
            } else {
                isAnnualIntroOfferEligible = true
            }
        } catch {
            // Keep catalog fallback prices so UI remains crisp when offline/simulator StoreKit isn't attached
            statusMessage = nil
        }

        await refreshEntitlements()
    }

    public func purchase(planID: String) async -> Bool {
        statusMessage = nil
        isLoading = true
        defer { isLoading = false }

        if storeProducts[planID] == nil {
            await loadProductsAndEntitlements()
        }

        guard let product = storeProducts[planID] else {
            statusMessage = "Unable to connect to the App Store right now. Please try again in a moment."
            return false
        }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try verifyTransaction(verification)
                await transaction.finish()
                await refreshEntitlements()
                statusMessage = "Welcome to FajrClub Pro!"
                HapticEngine.success()
                return true
            case .userCancelled:
                statusMessage = "Purchase cancelled."
                return false
            case .pending:
                statusMessage = "Purchase pending approval."
                return false
            @unknown default:
                return false
            }
        } catch {
            statusMessage = "Purchase failed: \(error.localizedDescription)"
            return false
        }
    }

    public func restorePurchases() async -> Bool {
        statusMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if isPro {
                statusMessage = "FajrClub Pro restored."
                HapticEngine.success()
                return true
            } else {
                statusMessage = "No active FajrClub Pro purchases found on this Apple ID."
                return false
            }
        } catch {
            statusMessage = "Restore failed: \(error.localizedDescription)"
            return false
        }
    }

    public func applyAffiliateCode(
        _ rawCode: String,
        remoteValidator: ((String) async -> AffiliatePartner?)? = nil
    ) async -> Bool {
        let normalized = AffiliateCodeNormalizer.normalize(rawCode)
        guard normalized.count >= 3 else {
            statusMessage = "Enter a valid MSA or creator code (e.g., UNCMSA)."
            return false
        }

        var matched: AffiliatePartner?
        if let remoteValidator {
            matched = await remoteValidator(normalized)
        }
        if matched == nil {
            matched = AffiliatePartner.knownPartners[normalized]
        }

        guard let partner = matched else {
            statusMessage = "Code \(normalized) was not recognized. Try UNCMSA, NCSU27, DUKE27, or MCC27."
            return false
        }

        appliedAffiliate = partner
        saveAffiliate(partner)
        if let active = lastVerifiedTransaction {
            onVerifiedProTransaction?(active.productID, active.originalID, active.environment)
        }
        statusMessage = "Applied \(partner.code). \(partner.iftarSharePercent)% of net proceeds support \(partner.partnerName)."
        HapticEngine.success()
        return true
    }

    public func clearAffiliateCode() {
        appliedAffiliate = nil
        AppConstants.sharedDefaults.removeObject(forKey: affiliateStorageKey)
        statusMessage = "Removed partner code."
    }

    private func refreshEntitlements() async {
        var foundPro = false
        var foundID: String?
        var verifiedMeta: (productID: String, originalID: UInt64, environment: String)?

        for await entitlement in Transaction.currentEntitlements {
            if let transaction = try? verifyTransaction(entitlement),
               AppConstants.Products.allProductIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                foundPro = true
                foundID = transaction.productID
                verifiedMeta = (
                    productID: transaction.productID,
                    originalID: transaction.originalID,
                    environment: Self.environmentLabel(for: transaction.environment)
                )
            }
        }

        isPro = foundPro
        activeProductID = foundID
        lastVerifiedTransaction = verifiedMeta
        if let verifiedMeta {
            onVerifiedProTransaction?(verifiedMeta.productID, verifiedMeta.originalID, verifiedMeta.environment)
        }
    }

    private static func environmentLabel(for environment: AppStore.Environment) -> String {
        switch environment {
        case .production: "production"
        case .sandbox: "sandbox"
        case .xcode: "xcode"
        default: "production"
        }
    }

    private func listenForTransactionUpdates() -> Task<Void, Never> {
        Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                if let transaction = try? self.verifyTransaction(update) {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }

    private func verifyTransaction<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreKitError.notEntitled
        case .verified(let safe):
            return safe
        }
    }

    private func loadSavedAffiliate() {
        guard let data = AppConstants.sharedDefaults.data(forKey: affiliateStorageKey),
              let partner = try? JSONDecoder().decode(AffiliatePartner.self, from: data) else {
            return
        }
        appliedAffiliate = partner
    }

    private func saveAffiliate(_ partner: AffiliatePartner) {
        if let data = try? JSONEncoder().encode(partner) {
            AppConstants.sharedDefaults.set(data, forKey: affiliateStorageKey)
        }
    }
}
