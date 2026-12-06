import XCTest
@testable import FajrClub

@MainActor
final class ClubAndAffiliateTests: XCTestCase {
    func testClubCodeNormalizationAndValidation() {
        XCTAssertEqual(ClubCodeValidator.normalize(" unc-msa "), "UNCMSA")
        XCTAssertTrue(ClubCodeValidator.isValidJoinCode("UNCMSA"))
        XCTAssertTrue(ClubCodeValidator.isValidJoinCode("demo27"))
        XCTAssertFalse(ClubCodeValidator.isValidJoinCode("ABC"))
        XCTAssertFalse(ClubCodeValidator.isValidJoinCode("TOOLONGCODE"))
    }

    func testJoinPreSeededUNCMSAClubAndRecordCheckIn() async throws {
        let service = FajrClubService(supabaseURL: nil, supabaseAnonKey: nil)
        try await service.deleteMyClubData()
        XCTAssertTrue(service.joinedClubs.isEmpty)

        let unc = try await service.joinClub(code: "uncmsa", displayName: "Fahmil")
        XCTAssertEqual(unc.code, "UNCMSA")
        XCTAssertTrue(unc.members.contains(where: { $0.isCurrentUser && $0.displayName == "Fahmil" }))

        let initialStreak = unc.members.first(where: \.isCurrentUser)?.currentStreak ?? 0
        try await service.recordFajrCheckIn(clubID: unc.id, localDateISO: "2026-12-05")
        let updatedStreak = service.joinedClubs.first(where: { $0.id == unc.id })?
            .members.first(where: \.isCurrentUser)?.currentStreak ?? 0
        XCTAssertEqual(updatedStreak, initialStreak + 1)

        // Same-day repeat check-in is idempotent (must not double-increment streak)
        try await service.recordFajrCheckIn(clubID: unc.id, localDateISO: "2026-12-05")
        let repeatStreak = service.joinedClubs.first(where: { $0.id == unc.id })?
            .members.first(where: \.isCurrentUser)?.currentStreak ?? 0
        XCTAssertEqual(repeatStreak, updatedStreak)

        // Clean up local test state
        try await service.deleteMyClubData()
    }

    func testCreateClubGeneratesSixCharCode() async throws {
        let service = FajrClubService(supabaseURL: nil, supabaseAnonKey: nil)
        let created = try await service.createClub(
            name: "MCC Charlotte Dawn",
            campusOrMasjid: "MCC Charlotte",
            displayName: "Fahmil"
        )
        XCTAssertEqual(created.code.count, 6)
        XCTAssertEqual(created.name, "MCC Charlotte Dawn")
        try await service.deleteMyClubData()
    }

    func testAffiliateCodeNormalizationAndPartnerAttribution() async {
        XCTAssertEqual(AffiliateCodeNormalizer.normalize(" unc-msa "), "UNCMSA")

        let subService = StoreKitSubscriptionService()
        subService.clearAffiliateCode()

        let applied = await subService.applyAffiliateCode("  uncmsa ")
        XCTAssertTrue(applied)
        XCTAssertEqual(subService.appliedAffiliate?.code, "UNCMSA")
        XCTAssertEqual(subService.appliedAffiliate?.partnerName, "UNC Chapel Hill MSA")
        XCTAssertEqual(subService.appliedAffiliate?.iftarSharePercent, 20)

        // Displayed price must match StoreKit 1:1 with zero misleading fake checkout override
        let annualPlan = subService.plans.first { $0.id == AppConstants.Products.annualID }
        XCTAssertNil(annualPlan?.discountedDisplayPrice)
        XCTAssertTrue(annualPlan?.detailNote.contains("UNC Chapel Hill MSA") == true)

        let invalid = await subService.applyAffiliateCode("INVALID999")
        XCTAssertFalse(invalid)

        subService.clearAffiliateCode()
        XCTAssertNil(subService.appliedAffiliate)
    }
}
