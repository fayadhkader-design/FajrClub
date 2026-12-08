import SwiftData
import SwiftUI
import UIKit

public struct ClubView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    @State private var joinCodeInput = ""
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false
    @State private var showCreateSheet = false
    @State private var newClubName = ""
    @State private var newClubCampus = ""
    @State private var copiedCode: String?
    @State private var clubPendingLeave: FajrClubGroup?
    @State private var clubForShareCard: FajrClubGroup?

    public init() {}

    private var todayISO: String {
        SharedAlarmStateStore.isoDayString()
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    joinClubSection

                    if appState.clubService.joinedClubs.isEmpty {
                        emptyClubState
                    } else {
                        ForEach(appState.clubService.joinedClubs) { club in
                            clubSection(club)
                        }
                    }

                    Text("MSA and creator partner codes share 20% of net Pro proceeds.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .refreshable {
                await appState.clubService.loadJoinedClubs()
            }
        }
        .navigationTitle("Clubs")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    HapticEngine.light()
                    if !appState.subscriptionService.isPro {
                        appState.presentPaywall(headline: "Create private Fajr clubs for friends or your MSA.")
                    } else {
                        showCreateSheet = true
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Create Club")
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            createClubSheet
        }
        .sheet(item: $clubForShareCard) { club in
            ClubShareCardSheet(
                club: club,
                todayISO: todayISO,
                hijriDate: IslamicCalendarHelper.hijriDateString(for: .now, dayOffset: appState.preferences.hijriDayOffset)
            )
        }
        .alert(
            "Leave \(clubPendingLeave?.name ?? "Club")?",
            isPresented: Binding(
                get: { clubPendingLeave != nil },
                set: { if !$0 { clubPendingLeave = nil } }
            )
        ) {
            Button("Leave Club", role: .destructive) {
                if let target = clubPendingLeave {
                    clubPendingLeave = nil
                    Task { await leaveClub(target) }
                }
            }
            Button("Cancel", role: .cancel) {
                clubPendingLeave = nil
            }
        } message: {
            Text("Your check-ins and membership for this club will be removed. You can rejoin anytime with its invite code.")
        }
    }

    // MARK: - Join by Code

    private var joinClubSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FajrSectionTitle("Join with a code")

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TextField("6-character code", text: $joinCodeInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(FajrType.code)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(FajrTheme.surfaceElevated)
                        )
                        .foregroundStyle(FajrTheme.textPrimary)

                    Button("Join") {
                        Task { await submitJoin(code: joinCodeInput) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FajrTheme.onAccent)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(FajrTheme.accent)
                    )
                    .disabled(joinCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(joinCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                }

                if let feedbackMessage {
                    Text(feedbackMessage)
                        .font(.footnote)
                        .foregroundStyle(feedbackIsError ? FajrTheme.destructive : FajrTheme.sage)
                }
            }
            .padding(14)
            .fajrGroup()
        }
    }

    // MARK: - Club Section with Horizontal Dawn Pulse Strip

    private func clubSection(_ club: FajrClubGroup) -> some View {
        let awakeCount = club.awakeCount(todayISO: todayISO)
        let total = max(1, club.members.count)
        let progress = Double(awakeCount) / Double(total)
        let currentUserCheckedIn = club.members.first(where: \.isCurrentUser)?.isAwakeToday(todayISO: todayISO) ?? false
        let sortedMembers = club.sortedLeaderboard

        return VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(club.name)
                        .font(FajrType.editorialTitle)
                        .foregroundStyle(FajrTheme.textPrimary)
                    if !club.campusOrMasjid.isEmpty {
                        Text(club.campusOrMasjid)
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }

                Spacer()

                HStack(spacing: 12) {
                    Button {
                        copyClubCode(club.code)
                    } label: {
                        HStack(spacing: 4) {
                            Text(copiedCode == club.code ? "Copied" : club.code)
                                .font(.footnote.weight(.medium).monospacedDigit())
                            Image(systemName: copiedCode == club.code ? "checkmark" : "doc.on.doc")
                                .font(.caption)
                        }
                        .foregroundStyle(copiedCode == club.code ? FajrTheme.sage : FajrTheme.textSecondary)
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button {
                            copyClubCode(club.code)
                        } label: {
                            Label("Copy Code (\(club.code))", systemImage: "doc.on.doc")
                        }
                        ShareLink(
                            item: "Join my FajrClub circle (\(club.name)) with code \(club.code). \(AppConstants.Legal.websiteURL.absoluteString)"
                        ) {
                            Label("Share Invite", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            clubPendingLeave = club
                        } label: {
                            Label("Leave Club", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body)
                            .foregroundStyle(FajrTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                }
            }

            // Horizontal Dawn Pulse Strip (Anti-Feed Brotherhood Check-In)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(awakeCount) of \(club.members.count) awake today")
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(awakeCount > 0 ? FajrTheme.sage : FajrTheme.textSecondary)
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(FajrTheme.textTertiary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(sortedMembers) { member in
                            let awake = member.isAwakeToday(todayISO: todayISO)
                            VStack(spacing: 5) {
                                ZStack {
                                    Circle()
                                        .fill(awake ? FajrTheme.sage.opacity(0.14) : FajrTheme.surfaceElevated)
                                        .frame(width: 40, height: 40)
                                    Circle()
                                        .stroke(awake ? FajrTheme.sage : FajrTheme.separator, lineWidth: awake ? 1.75 : 0.75)
                                        .frame(width: 40, height: 40)
                                    Text(initials(for: member.displayName))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(awake ? FajrTheme.sage : FajrTheme.textSecondary)
                                }
                                Text(firstWord(member.displayName))
                                    .font(.caption2)
                                    .foregroundStyle(awake ? FajrTheme.textPrimary : FajrTheme.textTertiary)
                                    .lineLimit(1)
                                    .frame(maxWidth: 48)
                            }
                        }
                    }
                }
            }

            // Primary Check-In Action
            HStack(spacing: 10) {
                Button {
                    Task { await checkInToClub(club) }
                } label: {
                    Text(currentUserCheckedIn ? "Checked In for Fajr" : "Check In for Fajr")
                }
                .buttonStyle(
                    FajrPrimaryButtonStyle(
                        tint: currentUserCheckedIn ? FajrTheme.sage.opacity(0.16) : FajrTheme.accent,
                        foreground: currentUserCheckedIn ? FajrTheme.sage : FajrTheme.onAccent
                    )
                )
                .disabled(currentUserCheckedIn)

                Button {
                    HapticEngine.light()
                    clubForShareCard = club
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body)
                        .foregroundStyle(FajrTheme.textPrimary)
                        .frame(width: 48, height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(FajrTheme.surfaceElevated)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share club card")
            }

            FajrHairline()

            // Quiet Member Streaks
            VStack(spacing: 0) {
                ForEach(Array(sortedMembers.enumerated()), id: \.element.id) { index, member in
                    let awake = member.isAwakeToday(todayISO: todayISO)
                    HStack(spacing: 10) {
                        Text(member.displayName)
                            .font(.subheadline.weight(member.isCurrentUser ? .semibold : .regular))
                            .foregroundStyle(FajrTheme.textPrimary)

                        if member.isCurrentUser {
                            Text("You")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textTertiary)
                        }

                        Spacer()

                        if awake {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FajrTheme.sage)
                        }

                        Text("\(member.currentStreak)d")
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(FajrTheme.accent)
                            .frame(minWidth: 32, alignment: .trailing)
                    }
                    .padding(.vertical, 9)

                    if index < sortedMembers.count - 1 {
                        FajrHairline()
                    }
                }
            }
        }
        .padding(18)
        .fajrGroup()
    }

    private var emptyClubState: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.2")
                .font(.title)
                .foregroundStyle(FajrTheme.textTertiary)
            Text("No Clubs Yet")
                .font(.headline)
                .foregroundStyle(FajrTheme.textPrimary)
            Text("Enter a 6-character invite code above, or tap + to start a private circle for friends, family, or your MSA.")
                .font(.footnote)
                .foregroundStyle(FajrTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .fajrGroup()
    }

    private var createClubSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Club Name", text: $newClubName)
                        .listRowBackground(FajrTheme.surface)
                    TextField("Campus or Masjid (Optional)", text: $newClubCampus)
                        .listRowBackground(FajrTheme.surface)
                } footer: {
                    Text("Creates a private 6-character invite code for daily Fajr check-ins. No chat feed or clutter.")
                }

                Section {
                    Button {
                        Task { await createClub() }
                    } label: {
                        Text("Create Club")
                            .frame(maxWidth: .infinity)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .disabled(newClubName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .listRowBackground(FajrTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FajrDawnCanvas())
            .navigationTitle("New Club")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showCreateSheet = false }
                }
            }
        }
    }

    // MARK: - Helpers

    private func initials(for name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let chars = parts.compactMap { $0.first }.map { String($0).uppercased() }
        return chars.isEmpty ? "?" : chars.joined()
    }

    private func firstWord(_ name: String) -> String {
        String(name.split(separator: " ").first ?? Substring(name))
    }

    private func submitJoin(code: String) async {
        let normalized = ClubCodeValidator.normalize(code)
        let alreadyMember = appState.clubService.joinedClubs.contains { $0.code == normalized }
        if !alreadyMember && !appState.subscriptionService.isPro && !appState.clubService.joinedClubs.isEmpty {
            appState.presentPaywall(headline: "Join and lead unlimited Fajr clubs.")
            return
        }
        do {
            let joined = try await appState.clubService.joinClub(
                code: code,
                displayName: appState.preferences.displayName
            )
            feedbackIsError = false
            feedbackMessage = "Joined \(joined.name)."
            joinCodeInput = ""
            HapticEngine.success()

            if appState.subscriptionService.appliedAffiliate == nil,
               let partner = await appState.clubService.validateAffiliateCode(joined.code) {
                _ = await appState.subscriptionService.applyAffiliateCode(partner.code) { _ in partner }
            }
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
            HapticEngine.warning()
        }
    }

    private func createClub() async {
        do {
            let created = try await appState.clubService.createClub(
                name: newClubName,
                campusOrMasjid: newClubCampus,
                displayName: appState.preferences.displayName
            )
            newClubName = ""
            newClubCampus = ""
            showCreateSheet = false
            feedbackIsError = false
            feedbackMessage = "Created \(created.name) (\(created.code))."
            HapticEngine.success()
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
            HapticEngine.warning()
        }
    }

    private func checkInToClub(_ club: FajrClubGroup) async {
        HapticEngine.success()
        do {
            try await appState.clubService.recordFajrCheckIn(clubID: club.id, localDateISO: todayISO)
            let log: DailyPrayerLog
            if let existing = logs.first(where: { $0.dateISO == todayISO }) {
                log = existing
            } else {
                let created = DailyPrayerLog(dateISO: todayISO, date: .now)
                modelContext.insert(created)
                log = created
            }
            log.fajrCompleted = true
            log.updatedAt = .now
            try? modelContext.save()
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
        }
    }

    private func copyClubCode(_ code: String) {
        UIPasteboard.general.string = code
        HapticEngine.light()
        copiedCode = code
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if copiedCode == code {
                copiedCode = nil
            }
        }
    }

    private func leaveClub(_ club: FajrClubGroup) async {
        do {
            try await appState.clubService.leaveClub(clubID: club.id)
            feedbackIsError = false
            feedbackMessage = "Left \(club.name)."
            HapticEngine.light()
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
            HapticEngine.warning()
        }
    }
}

private struct ClubShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss

    let club: FajrClubGroup
    let todayISO: String
    let hijriDate: String

    private var awakeCount: Int {
        club.awakeCount(todayISO: todayISO)
    }

    private var cardView: some View {
        let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
        let surface = Color(red: 0.098, green: 0.098, blue: 0.112)
        let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
        let sage = Color(red: 0.345, green: 0.659, blue: 0.510)
        let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
        let secondary = Color(red: 0.647, green: 0.631, blue: 0.604)

        return VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("FajrClub")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(copper)
                Spacer()
                Text(hijriDate)
                    .font(.caption)
                    .foregroundStyle(secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(club.name)
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(ink)
                if !club.campusOrMasjid.isEmpty {
                    Text(club.campusOrMasjid)
                        .font(.footnote)
                        .foregroundStyle(secondary)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("\(awakeCount) of \(club.members.count) awake for Fajr today")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(awakeCount > 0 ? sage : secondary)

                HStack(spacing: 10) {
                    ForEach(club.sortedLeaderboard.prefix(6)) { member in
                        let awake = member.isAwakeToday(todayISO: todayISO)
                        ZStack {
                            Circle()
                                .fill(awake ? sage.opacity(0.18) : surface)
                                .frame(width: 36, height: 36)
                            Circle()
                                .stroke(awake ? sage : Color.white.opacity(0.12), lineWidth: awake ? 1.5 : 0.75)
                                .frame(width: 36, height: 36)
                            Text(initials(for: member.displayName))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(awake ? sage : secondary)
                        }
                    }
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 0.5)

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Join with code")
                        .font(.caption2)
                        .foregroundStyle(secondary)
                    Text(club.code)
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(copper)
                }
                Spacer()
                Text("20% supports MSA Iftar")
                    .font(.caption2)
                    .foregroundStyle(secondary)
            }
        }
        .padding(24)
        .frame(width: 340)
        .background(canvas)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
        )
    }

    @MainActor
    private var renderedImage: UIImage {
        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 3.0
        return renderer.uiImage ?? UIImage()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                cardView
                    .padding(.top, 8)

                ShareLink(
                    item: Image(uiImage: renderedImage),
                    preview: SharePreview("\(club.name) · FajrClub", image: Image(uiImage: renderedImage))
                ) {
                    Label("Share Image Card", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(FajrPrimaryButtonStyle())

                ShareLink(
                    item: "Join \(club.name) on FajrClub with code \(club.code). \(AppConstants.Legal.websiteURL.absoluteString)"
                ) {
                    Text("Share Text Invite")
                }
                .buttonStyle(FajrSecondaryButtonStyle())

                Spacer()
            }
            .padding(20)
            .background(FajrDawnCanvas())
            .navigationTitle("Share Club")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func initials(for name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let chars = parts.compactMap { $0.first }.map { String($0).uppercased() }
        return chars.isEmpty ? "?" : chars.joined()
    }
}
