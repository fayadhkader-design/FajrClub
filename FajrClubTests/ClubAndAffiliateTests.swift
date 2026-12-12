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

    func testLeaveSingleClubPreservesOtherClubs() async throws {
        let service = FajrClubService(supabaseURL: nil, supabaseAnonKey: nil)
        try await service.deleteMyClubData()

        let unc = try await service.joinClub(code: "UNCMSA", displayName: "Fayadh")
        let demo = try await service.joinClub(code: "DEMO27", displayName: "Fayadh")
        XCTAssertEqual(service.joinedClubs.count, 2)

        try await service.leaveClub(clubID: unc.id)
        XCTAssertEqual(service.joinedClubs.count, 1)
        XCTAssertEqual(service.joinedClubs.first?.id, demo.id)

        try await service.deleteMyClubData()
    }

    func testUpdateDisplayNameSyncsAcrossJoinedClubs() async throws {
        let service = FajrClubService(supabaseURL: nil, supabaseAnonKey: nil)
        try await service.deleteMyClubData()

        _ = try await service.joinClub(code: "UNCMSA", displayName: "OldName")
        try await service.updateDisplayName("Fayadh K.")

        let updatedName = service.joinedClubs.first?.members.first(where: \.isCurrentUser)?.displayName
        XCTAssertEqual(updatedName, "Fayadh K.")

        try await service.deleteMyClubData()
    }

    func testAffiliateAttributionHasherProducesDeterministic64CharHex() {
        let h1 = AffiliateAttributionHasher.sha256Hex(originalTransactionID: 2000000123456789)
        let h2 = AffiliateAttributionHasher.sha256Hex(originalTransactionID: 2000000123456789)
        let h3 = AffiliateAttributionHasher.sha256Hex(originalTransactionID: 2000000123456790)

        XCTAssertEqual(h1, h2)
        XCTAssertNotEqual(h1, h3)
        XCTAssertEqual(h1.count, 64)
        XCTAssertTrue(h1.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) })
    }

    func testClubInviteMessageBuilderAndPhoneNumberDeduplication() {
        let clubMsg = ClubInviteMessageBuilder.clubInvite(clubName: "UNC Fajr Circle", code: " unc-msa ")
        XCTAssertTrue(clubMsg.contains("UNC Fajr Circle"))
        XCTAssertTrue(clubMsg.contains("UNCMSA"))

        let generalMsg = ClubInviteMessageBuilder.generalAppInvite(senderName: "Fayadh")
        XCTAssertTrue(generalMsg.contains("Fayadh"))

        let deduped = ClubInviteMessageBuilder.extractPhoneNumbers(from: [
            " (919) 555-0100 ",
            "919-555-0100",
            "+1 980 555 0199",
            "   ",
            "abc"
        ])
        XCTAssertEqual(deduped, ["(919) 555-0100", "+1 980 555 0199"])
    }

    func testClubAccessPolicyAllowsOneFreeClubCreateOrJoinAndRequiresProForMultiple() {
        // Free user with 0 clubs can create OR join 1 club
        XCTAssertTrue(ClubAccessPolicy.canCreateClub(isPro: false, joinedClubCount: 0))
        XCTAssertTrue(ClubAccessPolicy.canJoinClub(isPro: false, alreadyMember: false, joinedClubCount: 0))

        // Free user already in 1 club cannot create or join a 2nd club
        XCTAssertFalse(ClubAccessPolicy.canCreateClub(isPro: false, joinedClubCount: 1))
        XCTAssertFalse(ClubAccessPolicy.canJoinClub(isPro: false, alreadyMember: false, joinedClubCount: 1))
        // Re-entering an existing club code is still allowed
        XCTAssertTrue(ClubAccessPolicy.canJoinClub(isPro: false, alreadyMember: true, joinedClubCount: 1))

        // Pro user can create and join multiple clubs
        XCTAssertTrue(ClubAccessPolicy.canCreateClub(isPro: true, joinedClubCount: 1))
        XCTAssertTrue(ClubAccessPolicy.canCreateClub(isPro: true, joinedClubCount: 5))
        XCTAssertTrue(ClubAccessPolicy.canJoinClub(isPro: true, alreadyMember: false, joinedClubCount: 5))
    }

    func testCreateClubAddsExactlyOneCircleAndOperationInProgressErrorDescription() async throws {
        let service = FajrClubService(supabaseURL: nil, supabaseAnonKey: nil)
        try await service.deleteMyClubData()

        let created = try await service.createClub(
            name: "Dawn Roommates",
            campusOrMasjid: "Chapel Hill",
            displayName: "Fayadh"
        )
        XCTAssertEqual(service.joinedClubs.count, 1)
        XCTAssertEqual(service.joinedClubs.first?.id, created.id)
        XCTAssertEqual(service.joinedClubs.first?.code, created.code)
        XCTAssertFalse(ClubServiceError.operationInProgress.localizedDescription.isEmpty)

        try await service.deleteMyClubData()
    }

    func testNudgeMessageBuilderPersonalizesFirstNameAndCircle() {
        let personalized = ClubInviteMessageBuilder.nudgeMessage(
            friendName: "Bilal Ahmed",
            clubName: "UNC Fajr Circle"
        )
        XCTAssertTrue(personalized.contains("Assalamu alaikum Bilal!"))
        XCTAssertTrue(personalized.contains("UNC Fajr Circle"))
        XCTAssertFalse(personalized.contains("—"))

        let fallback = ClubInviteMessageBuilder.nudgeMessage(friendName: "   ", clubName: "")
        XCTAssertTrue(fallback.contains("Assalamu alaikum!"))
        XCTAssertTrue(fallback.contains("FajrClub"))
    }
}
