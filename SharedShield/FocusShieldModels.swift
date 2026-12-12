import CryptoKit
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

/// Active reason the Salah / Pre-Fajr Focus Shield is engaged.
/// Read by ShieldConfigurationExtension to render contextual prayer-aware copy.
public enum ShieldReason: String, Codable, Hashable, Sendable {
    case bedtimePreFajr
    case fajrWindow
    case dhuhrWindow
    case asrWindow
    case maghribWindow
    case ishaWindow
    case manualFocus

    public static func forPrayer(_ prayer: Prayer) -> ShieldReason {
        switch prayer {
        case .fajr: .fajrWindow
        case .dhuhr: .dhuhrWindow
        case .asr: .asrWindow
        case .maghrib: .maghribWindow
        case .isha: .ishaWindow
        }
    }

    public var shieldTitle: String {
        switch self {
        case .bedtimePreFajr: "Rest Before Fajr"
        case .fajrWindow: "Time for Fajr"
        case .dhuhrWindow: "Time for Dhuhr"
        case .asrWindow: "Time for Asr"
        case .maghribWindow: "Time for Maghrib"
        case .ishaWindow: "Time for Isha"
        case .manualFocus: "Salah Focus"
        }
    }

    public var associatedPrayer: Prayer? {
        switch self {
        case .fajrWindow: .fajr
        case .dhuhrWindow: .dhuhr
        case .asrWindow: .asr
        case .maghribWindow: .maghrib
        case .ishaWindow: .isha
        case .bedtimePreFajr, .manualFocus: nil
        }
    }

    public var shieldSubtitle: String {
        switch self {
        case .bedtimePreFajr:
            "Set your phone aside tonight so morning comes easier. Open FajrClub if you need to adjust your shield."
        case .fajrWindow, .dhuhrWindow, .asrWindow, .maghribWindow, .ishaWindow:
            "Take a few quiet minutes for prayer. Check in inside FajrClub whenever you are ready."
        case .manualFocus:
            "Distracting apps are paused while you pray. Open FajrClub whenever you are ready to return."
        }
    }
}

public extension DeviceActivityName {
    static var bedtimePreFajr: Self {
        Self("fajrclub.shield.bedtime")
    }

    static func salahWindow(for prayer: Prayer) -> Self {
        Self("fajrclub.shield.salah.\(prayer.rawValue)")
    }

    var shieldReason: ShieldReason {
        switch rawValue {
        case Self.bedtimePreFajr.rawValue: .bedtimePreFajr
        case Self.salahWindow(for: .fajr).rawValue: .fajrWindow
        case Self.salahWindow(for: .dhuhr).rawValue: .dhuhrWindow
        case Self.salahWindow(for: .asr).rawValue: .asrWindow
        case Self.salahWindow(for: .maghrib).rawValue: .maghribWindow
        case Self.salahWindow(for: .isha).rawValue: .ishaWindow
        default: .manualFocus
        }
    }
}

/// Persisted Focus Shield schedule and strict Accountability Partner unlock settings.
public struct FocusShieldConfig: Codable, Hashable, Sendable {
    public var bedtimeShieldEnabled: Bool
    public var bedtimeHour: Int
    public var bedtimeMinute: Int
    public var syncBedtimeToFajr: Bool
    public var sleepCycleTarget: Int
    public var salahWindowEnabled: Bool
    public var salahWindowMinutes: Int
    public var shieldedPrayers: Set<Prayer>
    public var dhikrUnlockEnabled: Bool
    public var strictPartnerUnlockEnabled: Bool
    public var partnerPairingSeed: String
    public var lastEmergencyOverrideDateISO: String?

    public init(
        bedtimeShieldEnabled: Bool = false,
        bedtimeHour: Int = 23,
        bedtimeMinute: Int = 0,
        syncBedtimeToFajr: Bool = false,
        sleepCycleTarget: Int = 5,
        salahWindowEnabled: Bool = false,
        salahWindowMinutes: Int = 15,
        shieldedPrayers: Set<Prayer> = Set(Prayer.allCases),
        dhikrUnlockEnabled: Bool = true,
        strictPartnerUnlockEnabled: Bool = false,
        partnerPairingSeed: String = AccountabilityCodeGenerator.generateSeed(),
        lastEmergencyOverrideDateISO: String? = nil
    ) {
        self.bedtimeShieldEnabled = bedtimeShieldEnabled
        self.bedtimeHour = bedtimeHour
        self.bedtimeMinute = bedtimeMinute
        self.syncBedtimeToFajr = syncBedtimeToFajr
        self.sleepCycleTarget = sleepCycleTarget
        self.salahWindowEnabled = salahWindowEnabled
        self.salahWindowMinutes = salahWindowMinutes
        self.shieldedPrayers = shieldedPrayers
        self.dhikrUnlockEnabled = dhikrUnlockEnabled
        self.strictPartnerUnlockEnabled = strictPartnerUnlockEnabled
        self.partnerPairingSeed = partnerPairingSeed
        self.lastEmergencyOverrideDateISO = lastEmergencyOverrideDateISO
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bedtimeShieldEnabled = try c.decodeIfPresent(Bool.self, forKey: .bedtimeShieldEnabled) ?? false
        bedtimeHour = try c.decodeIfPresent(Int.self, forKey: .bedtimeHour) ?? 23
        bedtimeMinute = try c.decodeIfPresent(Int.self, forKey: .bedtimeMinute) ?? 0
        syncBedtimeToFajr = try c.decodeIfPresent(Bool.self, forKey: .syncBedtimeToFajr) ?? false
        sleepCycleTarget = try c.decodeIfPresent(Int.self, forKey: .sleepCycleTarget) ?? 5
        salahWindowEnabled = try c.decodeIfPresent(Bool.self, forKey: .salahWindowEnabled) ?? false
        salahWindowMinutes = try c.decodeIfPresent(Int.self, forKey: .salahWindowMinutes) ?? 15
        shieldedPrayers = try c.decodeIfPresent(Set<Prayer>.self, forKey: .shieldedPrayers) ?? Set(Prayer.allCases)
        dhikrUnlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .dhikrUnlockEnabled) ?? true
        strictPartnerUnlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .strictPartnerUnlockEnabled) ?? false
        partnerPairingSeed = try c.decodeIfPresent(String.self, forKey: .partnerPairingSeed) ?? AccountabilityCodeGenerator.generateSeed()
        lastEmergencyOverrideDateISO = try c.decodeIfPresent(String.self, forKey: .lastEmergencyOverrideDateISO)
    }

    public func canUseEmergencyOverride(todayISO: String = Self.todayISOString()) -> Bool {
        lastEmergencyOverrideDateISO != todayISO
    }

    public static func todayISOString(for date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

/// Offline deterministic 4-digit rotating unlock code generator shared between a user and
/// their FajrClub accountability partner. Rotates every 10 minutes with ±1 window tolerance.
public enum AccountabilityCodeGenerator {
    public static let windowSeconds: TimeInterval = 600 // 10 minutes

    public static func generateSeed() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).compactMap { _ in alphabet.randomElement() })
    }

    public static func normalizeSeed(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    public static func code(forSeed seed: String, at date: Date = .now) -> String {
        let bucket = Int64(floor(date.timeIntervalSince1970 / windowSeconds))
        return code(forSeed: seed, bucket: bucket)
    }

    public static func verify(input: String, seed: String, at date: Date = .now) -> Bool {
        let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .filter(\.isNumber)
        guard cleaned.count == 4 else { return false }
        let currentBucket = Int64(floor(date.timeIntervalSince1970 / windowSeconds))
        // Allow current window or immediately preceding window to handle clock edges gracefully
        return cleaned == code(forSeed: seed, bucket: currentBucket)
            || cleaned == code(forSeed: seed, bucket: currentBucket - 1)
    }

    private static func code(forSeed seed: String, bucket: Int64) -> String {
        let normalized = normalizeSeed(seed)
        let message = Data("fajrclub.partner.\(normalized).\(bucket)".utf8)
        let digest = SHA256.hash(data: message)
        let bytes = Array(digest)
        let value = (UInt32(bytes[0]) << 24)
            | (UInt32(bytes[1]) << 16)
            | (UInt32(bytes[2]) << 8)
            | UInt32(bytes[3])
        return String(format: "%04u", value % 10_000)
    }
}

/// Pure-value summary of shielded targets for Anti-Pay-to-Pray Free (1 app) vs Pro (unlimited) checks.
public struct FocusShieldSelectionSummary: Hashable, Sendable {
    public let applicationCount: Int
    public let categoryCount: Int
    public let webDomainCount: Int

    public init(applicationCount: Int, categoryCount: Int, webDomainCount: Int) {
        self.applicationCount = applicationCount
        self.categoryCount = categoryCount
        self.webDomainCount = webDomainCount
    }

    public var totalCount: Int {
        applicationCount + categoryCount + webDomainCount
    }

    public var isEmpty: Bool {
        totalCount == 0
    }

    /// Free Forever allows 1 individual app; categories, web domains, or 2+ apps require Pro.
    public var exceedsFreeLimit: Bool {
        applicationCount > 1 || categoryCount > 0 || webDomainCount > 0
    }

    /// Specific human explanation shown when a Free user selects All Apps, a category, websites, or 2+ apps.
    public var proUpgradeReason: String? {
        guard exceedsFreeLimit else { return nil }
        if categoryCount > 0 {
            return "Pausing entire categories or all apps requires FajrClub Pro. Free includes 1 individual app."
        }
        if applicationCount > 1 {
            return "You selected \(applicationCount) apps. Free includes 1 individual app; Pro unlocks unlimited apps & categories."
        }
        return "Blocking websites requires FajrClub Pro. Free includes 1 individual app."
    }

    /// Context-aware headline for the Upgrade screen when Free limit is exceeded.
    public var proPaywallHeadline: String {
        if categoryCount > 0 {
            return "Pause all apps & categories with Pro."
        }
        if applicationCount > 1 {
            return "Pause unlimited distracting apps."
        }
        return "Unlock full Focus Shield protection."
    }
}

/// Shared App Group state bridge read/written by Main App, DeviceActivityMonitor,
/// ShieldConfiguration, and ShieldAction extensions. Zero tokens ever leave the device.
public enum FocusShieldStateStore {
    private static let configKey = "fajrclub.shield.config.v1"
    private static let selectionKey = "fajrclub.shield.selection.v1"
    private static let activeReasonKey = "fajrclub.shield.activeReason.v1"
    private static let isShieldEngagedKey = "fajrclub.shield.isEngaged.v1"
    private static let cachedIsProKey = "fajrclub.shield.cachedIsPro.v1"
    public static let unlockNotificationIdentifier = "fajrclub.shield.unlockReminder"

    public static func loadConfig() -> FocusShieldConfig {
        guard let data = AppConstants.sharedDefaults.data(forKey: configKey),
              let decoded = try? JSONDecoder().decode(FocusShieldConfig.self, from: data) else {
            let initial = FocusShieldConfig()
            saveConfig(initial)
            return initial
        }
        return decoded
    }

    public static func saveConfig(_ config: FocusShieldConfig) {
        if let data = try? JSONEncoder().encode(config) {
            AppConstants.sharedDefaults.set(data, forKey: configKey)
        }
    }

    public static func loadSelection() -> FamilyActivitySelection {
        guard let data = AppConstants.sharedDefaults.data(forKey: selectionKey),
              let decoded = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return FamilyActivitySelection()
        }
        return decoded
    }

    public static func saveSelection(_ selection: FamilyActivitySelection) {
        if let data = try? JSONEncoder().encode(selection) {
            AppConstants.sharedDefaults.set(data, forKey: selectionKey)
        }
    }

    public static func summary(for selection: FamilyActivitySelection) -> FocusShieldSelectionSummary {
        FocusShieldSelectionSummary(
            applicationCount: selection.applicationTokens.count,
            categoryCount: selection.categoryTokens.count,
            webDomainCount: selection.webDomainTokens.count
        )
    }

    public static var activeReason: ShieldReason? {
        get {
            guard let raw = AppConstants.sharedDefaults.string(forKey: activeReasonKey) else {
                return nil
            }
            return ShieldReason(rawValue: raw)
        }
        set {
            AppConstants.sharedDefaults.set(newValue?.rawValue, forKey: activeReasonKey)
        }
    }

    public static var isShieldEngaged: Bool {
        get { AppConstants.sharedDefaults.bool(forKey: isShieldEngagedKey) }
        set { AppConstants.sharedDefaults.set(newValue, forKey: isShieldEngagedKey) }
    }

    public static var cachedIsPro: Bool {
        get { AppConstants.sharedDefaults.bool(forKey: cachedIsProKey) }
        set { AppConstants.sharedDefaults.set(newValue, forKey: cachedIsProKey) }
    }

    /// Applies the user's selected opaque tokens into ManagedSettingsStore, respecting the
    /// Free Forever 1-app cap vs Pro unlimited apps, categories, and web domains.
    public static func applyShield(reason: ShieldReason, isPro: Bool? = nil) {
        let selection = loadSelection()
        let effectivePro = isPro ?? cachedIsPro
        let store = ManagedSettingsStore()

        if effectivePro {
            store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
            store.shield.applicationCategories = selection.categoryTokens.isEmpty
                ? nil
                : .specific(selection.categoryTokens)
            store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        } else {
            if let firstApp = selection.applicationTokens.first {
                store.shield.applications = [firstApp]
            } else {
                store.shield.applications = nil
            }
            store.shield.applicationCategories = nil
            store.shield.webDomains = nil
        }

        activeReason = reason
        isShieldEngaged = true
    }

    /// Clears all FajrClub ManagedSettings shields cleanly.
    public static func clearShield() {
        let store = ManagedSettingsStore()
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
        activeReason = nil
        isShieldEngaged = false
    }
}
