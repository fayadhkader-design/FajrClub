import Foundation

public enum AppConstants {
    public static var appGroupID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "FAJRCLUB_APP_GROUP_ID") as? String,
           !configured.isEmpty,
           !configured.contains("$(") {
            return configured
        }
        return "group.com.fayadhkader.fajrclub"
    }

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    public static var refreshTaskIdentifier: String {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.fayadhkader.fajrclub"
        return "\(bundleID).refresh-fajr-schedule"
    }

    public enum Legal {
        public static let websiteURL = URL(string: "https://fayadhkader-design.github.io/FajrClub-Web/")!
        public static let privacyPolicyURL = URL(string: "https://fayadhkader-design.github.io/FajrClub-Web/privacy.html")!
        public static let termsOfUseURL = URL(string: "https://fayadhkader-design.github.io/FajrClub-Web/terms.html")!
        public static let supportURL = URL(string: "https://fayadhkader-design.github.io/FajrClub-Web/support.html")!
    }

    public enum DeepLink {
        public static let scheme = "fajrclub"
        public static let todayTabURL = URL(string: "fajrclub://today")!
        public static let wakeMissionURL = URL(string: "fajrclub://wake-mission")!
        public static let alarmTabURL = URL(string: "fajrclub://alarm")!
        public static let clubsTabURL = URL(string: "fajrclub://clubs")!
        public static let shieldTabURL = URL(string: "fajrclub://shield")!
        public static let shieldUnlockURL = URL(string: "fajrclub://shield-unlock")!
    }

    public enum Products {
        public static let annualID = "fajrclub_pro_annual"
        public static let weeklyID = "fajrclub_pro_weekly"
        public static let lifetimeID = "fajrclub_pro_lifetime"
        public static let msaPromoOfferID = "msa_partner_15off"
        public static let allProductIDs = [annualID, weeklyID, lifetimeID]
    }

    public enum RuntimeConfig {
        public static var supabaseURL: URL? {
            guard let raw = sanitizedInfoString("FAJRCLUB_SUPABASE_URL"),
                  !raw.contains("your-project-ref") else {
                return nil
            }
            let normalized = raw.hasPrefix("http") ? raw : "https://\(raw)"
            return URL(string: normalized)
        }

        public static var supabaseAnonKey: String? {
            guard let key = sanitizedInfoString("FAJRCLUB_SUPABASE_ANON_KEY"),
                  !key.contains("your-supabase") else {
                return nil
            }
            return key
        }

        public static var revenueCatPublicKey: String? {
            guard let key = sanitizedInfoString("FAJRCLUB_REVENUECAT_PUBLIC_IOS_KEY"),
                  !key.contains("your_revenuecat") else {
                return nil
            }
            return key
        }

        public static var superwallPublicKey: String? {
            guard let key = sanitizedInfoString("FAJRCLUB_SUPERWALL_PUBLIC_API_KEY"),
                  !key.contains("your_superwall") else {
                return nil
            }
            return key
        }

        public static var isSupabaseConfigured: Bool {
            supabaseURL != nil && supabaseAnonKey != nil
        }

        private static func sanitizedInfoString(_ key: String) -> String? {
            guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
                return nil
            }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
            return trimmed
        }
    }
}
