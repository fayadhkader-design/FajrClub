import CryptoKit
import Foundation
import Observation

public enum AffiliateAttributionHasher {
    public static func sha256Hex(originalTransactionID: UInt64) -> String {
        let digest = SHA256.hash(data: Data("fajrclub.txn.\(originalTransactionID)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

public struct ClubMember: Codable, Hashable, Sendable, Identifiable {
    public var id: String { userID }
    public let userID: String
    public var displayName: String
    public var currentStreak: Int
    public var longestStreak: Int
    public var lastFajrDateISO: String?
    public var isCurrentUser: Bool

    public init(
        userID: String,
        displayName: String,
        currentStreak: Int,
        longestStreak: Int,
        lastFajrDateISO: String?,
        isCurrentUser: Bool = false
    ) {
        self.userID = userID
        self.displayName = displayName
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.lastFajrDateISO = lastFajrDateISO
        self.isCurrentUser = isCurrentUser
    }

    public func isAwakeToday(todayISO: String = SharedAlarmStateStore.isoDayString()) -> Bool {
        lastFajrDateISO == todayISO
    }
}

public struct FajrClubGroup: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let code: String
    public var name: String
    public var campusOrMasjid: String
    public var members: [ClubMember]

    public init(
        id: UUID = UUID(),
        code: String,
        name: String,
        campusOrMasjid: String,
        members: [ClubMember]
    ) {
        self.id = id
        self.code = code
        self.name = name
        self.campusOrMasjid = campusOrMasjid
        self.members = members
    }

    public func awakeCount(todayISO: String = SharedAlarmStateStore.isoDayString()) -> Int {
        members.filter { $0.isAwakeToday(todayISO: todayISO) }.count
    }

    public var sortedLeaderboard: [ClubMember] {
        members.sorted { lhs, rhs in
            if lhs.currentStreak != rhs.currentStreak {
                return lhs.currentStreak > rhs.currentStreak
            }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }
}

public enum ClubServiceError: LocalizedError, Sendable {
    case invalidCode
    case clubNotFound(String)
    case invalidClubName
    case operationInProgress
    case networkFailure(String)
    case missingSupabaseConfig

    public var errorDescription: String? {
        switch self {
        case .invalidCode:
            "Enter a 6-character uppercase club code (for example, DEMO27 or UNCMSA)."
        case .clubNotFound(let code):
            "No club found with code \(code). Try DEMO27 or UNCMSA, or create your own."
        case .invalidClubName:
            "Club name must be at least 2 characters."
        case .operationInProgress:
            "Please wait a moment while your request completes."
        case .networkFailure(let detail):
            "Could not sync with Supabase: \(detail)"
        case .missingSupabaseConfig:
            "Supabase credentials are not configured yet."
        }
    }
}

public enum ClubCodeValidator {
    public static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    public static func isValidJoinCode(_ code: String) -> Bool {
        let normalized = normalize(code)
        return normalized.count == 6
    }

    public static func generateRandomCode() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).compactMap { _ in alphabet.randomElement() })
    }
}

@MainActor
public protocol ClubServicing: AnyObject {
    var backendLabel: String { get }
    var joinedClubs: [FajrClubGroup] { get }
    var isSyncing: Bool { get }
    var lastError: String? { get }
    func loadJoinedClubs() async
    func joinClub(code: String, displayName: String) async throws -> FajrClubGroup
    func createClub(name: String, campusOrMasjid: String, displayName: String) async throws -> FajrClubGroup
    func recordFajrCheckIn(clubID: UUID, localDateISO: String) async throws
    func leaveClub(clubID: UUID) async throws
    func updateDisplayName(_ newName: String) async throws
    func validateAffiliateCode(_ code: String) async -> AffiliatePartner?
    func recordAffiliateAttribution(code: String, productID: String, originalTransactionID: UInt64, environment: String) async
    func deleteMyClubData() async throws
}

/// Real Supabase REST + Anonymous Auth + Postgres RPC client matching `supabase/schema.sql`.
/// Automatically used whenever `SUPABASE_URL` & `SUPABASE_ANON_KEY` are supplied via `Config/Secrets.xcconfig`.
public actor SupabaseRESTClient {
    private let baseURL: URL
    private let anonKey: String
    private let session: URLSession
    private var accessToken: String?
    private var refreshToken: String?
    private var userID: String?

    private let tokenKey = "fajrclub.supabase.accessToken"
    private let refreshTokenKey = "fajrclub.supabase.refreshToken"
    private let userIDKey = "fajrclub.supabase.userID"

    private struct AuthResponse: Decodable {
        struct AuthUser: Decodable { let id: String }
        let access_token: String
        let refresh_token: String?
        let user: AuthUser
    }

    public init(baseURL: URL, anonKey: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.session = session
        self.accessToken = AppConstants.sharedDefaults.string(forKey: tokenKey)
        self.refreshToken = AppConstants.sharedDefaults.string(forKey: refreshTokenKey)
        self.userID = AppConstants.sharedDefaults.string(forKey: userIDKey)
    }

    public func ensureAnonymousSession() async throws -> (token: String, userID: String) {
        if let accessToken, let userID, !accessToken.isEmpty, !userID.isEmpty {
            return (accessToken, userID)
        }
        return try await signUpAnonymous()
    }

    private func signUpAnonymous() async throws -> (token: String, userID: String) {
        let url = baseURL.appendingPathComponent("auth/v1/signup")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ClubServiceError.networkFailure("Anonymous auth failed")
        }

        let decoded = try JSONDecoder().decode(AuthResponse.self, from: data)
        persistSession(decoded)
        return (decoded.access_token, decoded.user.id)
    }

    /// Refreshes an expired 1-hour Supabase JWT using the stored refresh token,
    /// falling back to clean re-authentication if refresh fails.
    private func refreshOrReauthenticate() async throws -> (token: String, userID: String) {
        if let refreshToken, !refreshToken.isEmpty {
            var components = URLComponents(url: baseURL.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
            components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
            var request = URLRequest(url: components.url!)
            request.httpMethod = "POST"
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken])

            if let (data, response) = try? await session.data(for: request),
               let http = response as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(AuthResponse.self, from: data) {
                persistSession(decoded)
                return (decoded.access_token, decoded.user.id)
            }
        }
        clearCachedSession()
        return try await signUpAnonymous()
    }

    private func persistSession(_ decoded: AuthResponse) {
        accessToken = decoded.access_token
        if let rt = decoded.refresh_token, !rt.isEmpty {
            refreshToken = rt
            AppConstants.sharedDefaults.set(rt, forKey: refreshTokenKey)
        }
        userID = decoded.user.id
        AppConstants.sharedDefaults.set(decoded.access_token, forKey: tokenKey)
        AppConstants.sharedDefaults.set(decoded.user.id, forKey: userIDKey)
    }

    private func performAuthorizedRequest(_ makeRequest: (String) -> URLRequest) async throws -> (Data, HTTPURLResponse, String) {
        var auth = try await ensureAnonymousSession()
        var (data, response) = try await session.data(for: makeRequest(auth.token))
        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            auth = try await refreshOrReauthenticate()
            (data, response) = try await session.data(for: makeRequest(auth.token))
        }
        guard let http = response as? HTTPURLResponse else {
            throw ClubServiceError.networkFailure("Invalid HTTP response")
        }
        return (data, http, auth.userID)
    }

    public func callRPC(name: String, payload: [String: Any]) async throws -> Data {
        let bodyData = try JSONSerialization.data(withJSONObject: payload)
        let url = baseURL.appendingPathComponent("rest/v1/rpc/\(name)")
        let (data, http, _) = try await performAuthorizedRequest { token in
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = bodyData
            return request
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "HTTP error"
            throw ClubServiceError.networkFailure(body)
        }
        return data
    }

    public func callPublicRPC(name: String, payload: [String: Any]) async -> Bool {
        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else {
            return false
        }
        let url = baseURL.appendingPathComponent("rest/v1/rpc/\(name)")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = bodyData

        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return false
        }
        return true
    }

    public func fetchJoinedClubs() async throws -> [FajrClubGroup] {
        var components = URLComponents(url: baseURL.appendingPathComponent("rest/v1/clubs"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "select", value: "id,code,name,campus_or_masjid,club_members(user_id,display_name,current_streak,longest_streak,last_fajr_date)")
        ]
        let url = components.url!
        let (data, http, currentUserID) = try await performAuthorizedRequest { token in
            var request = URLRequest(url: url)
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            return request
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ClubServiceError.networkFailure("Unable to load clubs")
        }

        struct RemoteMember: Decodable {
            let user_id: String
            let display_name: String
            let current_streak: Int
            let longest_streak: Int
            let last_fajr_date: String?
        }

        struct RemoteClub: Decodable {
            let id: UUID
            let code: String
            let name: String
            let campus_or_masjid: String
            let club_members: [RemoteMember]
        }

        let remoteClubs = try JSONDecoder().decode([RemoteClub].self, from: data)
        return remoteClubs.map { club in
            FajrClubGroup(
                id: club.id,
                code: club.code,
                name: club.name,
                campusOrMasjid: club.campus_or_masjid,
                members: club.club_members.map { m in
                    ClubMember(
                        userID: m.user_id,
                        displayName: m.display_name,
                        currentStreak: m.current_streak,
                        longestStreak: m.longest_streak,
                        lastFajrDateISO: m.last_fajr_date,
                        isCurrentUser: m.user_id.caseInsensitiveCompare(currentUserID) == .orderedSame
                    )
                }
            )
        }
    }

    public func lookupAffiliateCode(_ code: String) async -> AffiliatePartner? {
        var components = URLComponents(url: baseURL.appendingPathComponent("rest/v1/affiliate_codes"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "select", value: "code,partner_name,partner_type,discount_percent,iftar_share_percent"),
            URLQueryItem(name: "code", value: "eq.\(code)"),
            URLQueryItem(name: "is_active", value: "eq.true"),
            URLQueryItem(name: "limit", value: "1")
        ]
        var request = URLRequest(url: components.url!)
        request.setValue(anonKey, forHTTPHeaderField: "apikey")

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }

        struct Row: Decodable {
            let code: String
            let partner_name: String
            let partner_type: String
            let discount_percent: Int
            let iftar_share_percent: Int
        }

        guard let row = (try? JSONDecoder().decode([Row].self, from: data))?.first else {
            return nil
        }

        return AffiliatePartner(
            code: row.code,
            partnerName: row.partner_name,
            partnerType: row.partner_type,
            discountPercent: row.discount_percent,
            iftarSharePercent: row.iftar_share_percent
        )
    }

    public func clearCachedSession() {
        accessToken = nil
        refreshToken = nil
        userID = nil
        AppConstants.sharedDefaults.removeObject(forKey: tokenKey)
        AppConstants.sharedDefaults.removeObject(forKey: refreshTokenKey)
        AppConstants.sharedDefaults.removeObject(forKey: userIDKey)
    }
}

/// Production-ready Club Service that talks directly to Supabase Postgres/RLS when configured,
/// and falls back cleanly to a persisted interactive local club store pre-seeded with `DEMO27`
/// and `UNCMSA` so onboarding, Simulator demos, and Apple App Review work out of the box.
@MainActor
@Observable
public final class FajrClubService: ClubServicing {
    public private(set) var joinedClubs: [FajrClubGroup] = []
    public private(set) var isSyncing: Bool = false
    public private(set) var lastError: String?

    private let storageKey = "fajrclub.localClubs.v1"
    private let currentUserIDKey = "fajrclub.localUserID.v1"
    private let supabaseClient: SupabaseRESTClient?
    private var localDirectory: [String: FajrClubGroup] = [:]
    private var isCreatingClubInFlight = false
    private var isJoiningClubInFlight = false

    public var backendLabel: String {
        supabaseClient != nil ? "Synced" : "Offline"
    }

    private var localUserID: String {
        if let existing = AppConstants.sharedDefaults.string(forKey: currentUserIDKey) {
            return existing
        }
        let created = "local-\(UUID().uuidString.prefix(8))"
        AppConstants.sharedDefaults.set(created, forKey: currentUserIDKey)
        return created
    }

    public init(supabaseURL: URL? = AppConstants.RuntimeConfig.supabaseURL,
                supabaseAnonKey: String? = AppConstants.RuntimeConfig.supabaseAnonKey) {
        if let supabaseURL, let supabaseAnonKey {
            self.supabaseClient = SupabaseRESTClient(baseURL: supabaseURL, anonKey: supabaseAnonKey)
        } else {
            self.supabaseClient = nil
        }
        seedLocalDirectory()
        loadLocalClubs()
    }

    public func loadJoinedClubs() async {
        lastError = nil
        guard let supabaseClient else {
            loadLocalClubs()
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            joinedClubs = try await supabaseClient.fetchJoinedClubs()
        } catch {
            lastError = error.localizedDescription
            loadLocalClubs()
        }
    }

    public func joinClub(code: String, displayName: String) async throws -> FajrClubGroup {
        guard !isJoiningClubInFlight else {
            throw ClubServiceError.operationInProgress
        }
        isJoiningClubInFlight = true
        defer { isJoiningClubInFlight = false }

        lastError = nil
        let normalized = ClubCodeValidator.normalize(code)
        guard ClubCodeValidator.isValidJoinCode(normalized) else {
            throw ClubServiceError.invalidCode
        }
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let memberName = cleanName.isEmpty ? "You" : cleanName

        if let supabaseClient {
            isSyncing = true
            defer { isSyncing = false }
            _ = try await supabaseClient.callRPC(
                name: "join_club_by_code",
                payload: ["p_code": normalized, "p_display_name": memberName]
            )
            let updated = try await supabaseClient.fetchJoinedClubs()
            joinedClubs = updated
            if let joined = updated.first(where: { $0.code == normalized }) {
                return joined
            }
            throw ClubServiceError.clubNotFound(normalized)
        }

        // Interactive local mode (pre-seeded DEMO27 & UNCMSA + any created club)
        if let existingJoined = joinedClubs.first(where: { $0.code == normalized }) {
            return existingJoined
        }

        guard var target = localDirectory[normalized] else {
            throw ClubServiceError.clubNotFound(normalized)
        }

        if !target.members.contains(where: { $0.isCurrentUser }) {
            target.members.append(
                ClubMember(
                    userID: localUserID,
                    displayName: memberName,
                    currentStreak: 1,
                    longestStreak: 1,
                    lastFajrDateISO: nil,
                    isCurrentUser: true
                )
            )
        }
        joinedClubs.insert(target, at: 0)
        persistLocalClubs()
        return target
    }

    public func createClub(name: String, campusOrMasjid: String, displayName: String) async throws -> FajrClubGroup {
        guard !isCreatingClubInFlight else {
            throw ClubServiceError.operationInProgress
        }
        isCreatingClubInFlight = true
        defer { isCreatingClubInFlight = false }

        lastError = nil
        let cleanClubName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanClubName.count >= 2 else {
            throw ClubServiceError.invalidClubName
        }
        let cleanCampus = campusOrMasjid.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUser = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let memberName = cleanUser.isEmpty ? "You" : cleanUser

        if let supabaseClient {
            isSyncing = true
            defer { isSyncing = false }
            let data = try await supabaseClient.callRPC(
                name: "create_club",
                payload: [
                    "p_name": cleanClubName,
                    "p_campus_or_masjid": cleanCampus,
                    "p_display_name": memberName
                ]
            )
            struct CreatedResponse: Decodable {
                let id: UUID?
                let code: String
            }
            let created = try JSONDecoder().decode(CreatedResponse.self, from: data)
            let normalizedCreatedCode = ClubCodeValidator.normalize(created.code)
            let updated = try await supabaseClient.fetchJoinedClubs()
            joinedClubs = updated
            if let match = updated.first(where: { ClubCodeValidator.normalize($0.code) == normalizedCreatedCode }) {
                return match
            }
            // Never fall through and fabricate a second duplicate local club when Supabase already created one.
            let synthesized = FajrClubGroup(
                id: created.id ?? UUID(),
                code: normalizedCreatedCode,
                name: cleanClubName,
                campusOrMasjid: cleanCampus,
                members: [
                    ClubMember(
                        userID: localUserID,
                        displayName: memberName,
                        currentStreak: 0,
                        longestStreak: 0,
                        lastFajrDateISO: nil,
                        isCurrentUser: true
                    )
                ]
            )
            joinedClubs.insert(synthesized, at: 0)
            return synthesized
        }

        let code = ClubCodeValidator.generateRandomCode()
        let newClub = FajrClubGroup(
            code: code,
            name: cleanClubName,
            campusOrMasjid: cleanCampus.isEmpty ? "Private 5 AM Circle" : cleanCampus,
            members: [
                ClubMember(
                    userID: localUserID,
                    displayName: memberName,
                    currentStreak: 1,
                    longestStreak: 1,
                    lastFajrDateISO: nil,
                    isCurrentUser: true
                )
            ]
        )
        localDirectory[code] = newClub
        joinedClubs.insert(newClub, at: 0)
        persistLocalClubs()
        return newClub
    }

    public func recordFajrCheckIn(clubID: UUID, localDateISO: String = SharedAlarmStateStore.isoDayString()) async throws {
        lastError = nil

        if let supabaseClient {
            isSyncing = true
            defer { isSyncing = false }
            _ = try await supabaseClient.callRPC(
                name: "record_fajr_checkin",
                payload: [
                    "p_club_id": clubID.uuidString,
                    "p_local_date": localDateISO
                ]
            )
            joinedClubs = try await supabaseClient.fetchJoinedClubs()
            return
        }

        guard let index = joinedClubs.firstIndex(where: { $0.id == clubID }) else { return }
        var club = joinedClubs[index]
        if let memberIdx = club.members.firstIndex(where: { $0.isCurrentUser }) {
            var member = club.members[memberIdx]
            if member.lastFajrDateISO != localDateISO {
                member.currentStreak += 1
                member.longestStreak = max(member.longestStreak, member.currentStreak)
                member.lastFajrDateISO = localDateISO
                club.members[memberIdx] = member
                joinedClubs[index] = club
                persistLocalClubs()
            }
        }
    }

    public func leaveClub(clubID: UUID) async throws {
        lastError = nil
        if let supabaseClient {
            isSyncing = true
            defer { isSyncing = false }
            _ = try await supabaseClient.callRPC(
                name: "leave_club",
                payload: ["p_club_id": clubID.uuidString]
            )
            joinedClubs = try await supabaseClient.fetchJoinedClubs()
            return
        }

        joinedClubs.removeAll { $0.id == clubID }
        persistLocalClubs()
    }

    public func updateDisplayName(_ newName: String) async throws {
        lastError = nil
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        if let supabaseClient {
            if !joinedClubs.isEmpty {
                isSyncing = true
                defer { isSyncing = false }
                _ = try await supabaseClient.callRPC(
                    name: "update_my_display_name",
                    payload: ["p_display_name": clean]
                )
                joinedClubs = try await supabaseClient.fetchJoinedClubs()
            }
            return
        }

        for i in joinedClubs.indices {
            if let mIdx = joinedClubs[i].members.firstIndex(where: \.isCurrentUser) {
                joinedClubs[i].members[mIdx].displayName = clean
            }
        }
        persistLocalClubs()
    }

    public func validateAffiliateCode(_ code: String) async -> AffiliatePartner? {
        let normalized = AffiliateCodeNormalizer.normalize(code)
        if let supabaseClient, let remote = await supabaseClient.lookupAffiliateCode(normalized) {
            return remote
        }
        return AffiliatePartner.knownPartners[normalized]
    }

    public func recordAffiliateAttribution(
        code: String,
        productID: String,
        originalTransactionID: UInt64,
        environment: String
    ) async {
        guard let supabaseClient else { return }
        let normalized = AffiliateCodeNormalizer.normalize(code)
        guard normalized.count >= 3 else { return }
        let hash = AffiliateAttributionHasher.sha256Hex(originalTransactionID: originalTransactionID)
        _ = await supabaseClient.callPublicRPC(
            name: "record_affiliate_attribution",
            payload: [
                "p_code": normalized,
                "p_product_id": productID,
                "p_transaction_hash": hash,
                "p_environment": environment
            ]
        )
    }

    public func deleteMyClubData() async throws {
        lastError = nil
        if let supabaseClient {
            isSyncing = true
            defer { isSyncing = false }
            _ = try await supabaseClient.callRPC(name: "delete_my_club_data", payload: [:])
            await supabaseClient.clearCachedSession()
        }
        joinedClubs = []
        AppConstants.sharedDefaults.removeObject(forKey: storageKey)
    }

    // MARK: - Local Interactive Seeding (DEMO27 & UNCMSA)

    private func seedLocalDirectory() {
        let today = SharedAlarmStateStore.isoDayString()
        let yesterday = SharedAlarmStateStore.isoDayString(
            for: Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        )

        let uncClub = FajrClubGroup(
            id: UUID(uuidString: "A1B2C3D4-1111-4444-8888-100000000001")!,
            code: "UNCMSA",
            name: "UNC Chapel Hill 5 AM Club",
            campusOrMasjid: "UNC Chapel Hill MSA",
            members: [
                ClubMember(userID: "unc-1", displayName: "Zayd A.", currentStreak: 21, longestStreak: 28, lastFajrDateISO: today),
                ClubMember(userID: "unc-2", displayName: "Amina K.", currentStreak: 17, longestStreak: 19, lastFajrDateISO: today),
                ClubMember(userID: "unc-3", displayName: "Omar H.", currentStreak: 14, longestStreak: 16, lastFajrDateISO: today),
                ClubMember(userID: "unc-4", displayName: "Mariam S.", currentStreak: 11, longestStreak: 15, lastFajrDateISO: today),
                ClubMember(userID: "unc-5", displayName: "Bilal R.", currentStreak: 9, longestStreak: 12, lastFajrDateISO: yesterday),
                ClubMember(userID: "unc-6", displayName: "Hana M.", currentStreak: 6, longestStreak: 10, lastFajrDateISO: today)
            ]
        )

        let demoClub = FajrClubGroup(
            id: UUID(uuidString: "A1B2C3D4-1111-4444-8888-100000000002")!,
            code: "DEMO27",
            name: "Ramadan 2027 Early Risers",
            campusOrMasjid: "FajrClub Pilot Circle",
            members: [
                ClubMember(userID: "demo-1", displayName: "Yusuf N.", currentStreak: 18, longestStreak: 22, lastFajrDateISO: today),
                ClubMember(userID: "demo-2", displayName: "Nadia T.", currentStreak: 15, longestStreak: 15, lastFajrDateISO: today),
                ClubMember(userID: "demo-3", displayName: "Tariq B.", currentStreak: 10, longestStreak: 14, lastFajrDateISO: today),
                ClubMember(userID: "demo-4", displayName: "Layla F.", currentStreak: 8, longestStreak: 11, lastFajrDateISO: yesterday)
            ]
        )

        localDirectory["UNCMSA"] = uncClub
        localDirectory["DEMO27"] = demoClub
    }

    private func loadLocalClubs() {
        if let data = AppConstants.sharedDefaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([FajrClubGroup].self, from: data) {
            joinedClubs = saved
            return
        }

        // Pre-populate DEMO27 with current user enrolled so first launch & App Review see a living club immediately
        if var demo = localDirectory["DEMO27"] {
            demo.members.append(
                ClubMember(
                    userID: localUserID,
                    displayName: "You",
                    currentStreak: 3,
                    longestStreak: 5,
                    lastFajrDateISO: nil,
                    isCurrentUser: true
                )
            )
            joinedClubs = [demo]
            persistLocalClubs()
        }
    }

    private func persistLocalClubs() {
        if let data = try? JSONEncoder().encode(joinedClubs) {
            AppConstants.sharedDefaults.set(data, forKey: storageKey)
        }
    }

    #if DEBUG
    public func seedDebugPreviewClubs() {
        let today = SharedAlarmStateStore.isoDayString()
        let unc = FajrClubGroup(
            code: "UNCMSA",
            name: "UNC Fajr Circle",
            campusOrMasjid: "UNC Chapel Hill MSA",
            members: [
                ClubMember(userID: localUserID, displayName: "Fayadh", currentStreak: 14, longestStreak: 21, lastFajrDateISO: today, isCurrentUser: true),
                ClubMember(userID: "u-bilal", displayName: "Bilal Ahmed", currentStreak: 19, longestStreak: 30, lastFajrDateISO: today),
                ClubMember(userID: "u-maryam", displayName: "Maryam S.", currentStreak: 11, longestStreak: 16, lastFajrDateISO: today),
                ClubMember(userID: "u-omar", displayName: "Omar Farooq", currentStreak: 7, longestStreak: 12, lastFajrDateISO: nil),
                ClubMember(userID: "u-yusuf", displayName: "Yusuf K.", currentStreak: 4, longestStreak: 9, lastFajrDateISO: nil)
            ]
        )
        let roommates = FajrClubGroup(
            code: "DAWN05",
            name: "Roommates",
            campusOrMasjid: "Chapel Hill",
            members: [
                ClubMember(userID: localUserID, displayName: "Fayadh", currentStreak: 14, longestStreak: 21, lastFajrDateISO: today, isCurrentUser: true),
                ClubMember(userID: "u-zaid", displayName: "Zaid H.", currentStreak: 6, longestStreak: 10, lastFajrDateISO: nil)
            ]
        )
        joinedClubs = [unc, roommates]
    }
    #endif
}
