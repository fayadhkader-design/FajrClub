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

    public init() {}

    private var todayISO: String {
        SharedAlarmStateStore.isoDayString()
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    joinClubCard
                    if appState.clubService.joinedClubs.isEmpty {
                        emptyClubCard
                    } else {
                        ForEach(appState.clubService.joinedClubs) { club in
                            clubCard(club)
                        }
                    }
                    msaIftarBanner
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .refreshable {
                await appState.clubService.loadJoinedClubs()
            }
        }
        .navigationTitle("5 AM Clubs")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    HapticEngine.light()
                    if !appState.subscriptionService.isPro {
                        appState.presentPaywall(headline: "Create & lead unlimited MSA & friend clubs")
                    } else {
                        showCreateSheet = true
                    }
                } label: {
                    Label("Create Club", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                }
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            createClubSheet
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
            Text("Your check-ins and membership for this club will be removed. You can rejoin anytime using its 6-character code.")
        }
    }

    private var joinClubCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("JOIN AN MSA OR FRIEND CLUB")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
                Spacer()
                Text(appState.clubService.backendLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FajrTheme.emerald)
            }

            HStack(spacing: 10) {
                TextField("6-char code (e.g. UNCMSA)", text: $joinCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced, weight: .bold))
                    .padding(12)
                    .background(FajrTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(FajrTheme.textPrimary)

                Button("Join") {
                    Task { await submitJoin(code: joinCodeInput) }
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FajrTheme.obsidian)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(FajrTheme.horizonGold)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 8) {
                Text("Quick try:")
                    .font(.caption2)
                    .foregroundStyle(FajrTheme.textMuted)
                quickCodeChip("UNCMSA")
                quickCodeChip("DEMO27")
            }

            if let feedbackMessage {
                Text(feedbackMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(feedbackIsError ? FajrTheme.coralWarning : FajrTheme.emerald)
            }
        }
        .padding(16)
        .fajrCard()
    }

    private func quickCodeChip(_ code: String) -> some View {
        Button(code) {
            joinCodeInput = code
            Task { await submitJoin(code: code) }
        }
        .font(.system(.caption2, design: .monospaced, weight: .bold))
        .foregroundStyle(FajrTheme.horizonGold)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(FajrTheme.horizonGold.opacity(0.14))
        .clipShape(Capsule())
    }

    private func clubCard(_ club: FajrClubGroup) -> some View {
        let awakeCount = club.awakeCount(todayISO: todayISO)
        let total = max(1, club.members.count)
        let progress = Double(awakeCount) / Double(total)
        let currentUserCheckedIn = club.members.first(where: \.isCurrentUser)?.isAwakeToday(todayISO: todayISO) ?? false

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(club.name)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text(club.campusOrMasjid)
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    Button {
                        copyClubCode(club.code)
                    } label: {
                        HStack(spacing: 4) {
                            Text(copiedCode == club.code ? "Copied" : club.code)
                            Image(systemName: copiedCode == club.code ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .font(.system(.caption, design: .monospaced, weight: .heavy))
                        .foregroundStyle(FajrTheme.obsidian)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(copiedCode == club.code ? FajrTheme.emerald : FajrTheme.horizonGold)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button {
                            copyClubCode(club.code)
                        } label: {
                            Label("Copy Invite Code (\(club.code))", systemImage: "doc.on.doc")
                        }
                        Button(role: .destructive) {
                            clubPendingLeave = club
                        } label: {
                            Label("Leave Club", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
            }

            // Daily Awake Pulse
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(awakeCount)/\(club.members.count) awake for Fajr today")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FajrTheme.emerald)
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                ProgressView(value: progress)
                    .tint(FajrTheme.emerald)
            }

            // 1-Tap Check-In + Share Invite
            HStack(spacing: 10) {
                Button {
                    Task { await checkInToClub(club) }
                } label: {
                    Label(
                        currentUserCheckedIn ? "Checked In Today" : "I'm Awake for Fajr",
                        systemImage: currentUserCheckedIn ? "checkmark.seal.fill" : "sunrise.fill"
                    )
                }
                .buttonStyle(
                    FajrPrimaryButtonStyle(
                        fill: currentUserCheckedIn ? FajrTheme.emeraldGradient : FajrTheme.goldGradient,
                        foreground: FajrTheme.obsidian
                    )
                )
                .disabled(currentUserCheckedIn)

                ShareLink(
                    item: "Join my 5 AM FajrClub (\(club.name)) with code \(club.code)! Download FajrClub: \(AppConstants.Legal.websiteURL.absoluteString)"
                ) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                        .frame(width: 48, height: 48)
                        .background(FajrTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(FajrTheme.borderStrong, lineWidth: 1)
                        )
                }
            }

            Divider().overlay(FajrTheme.border)

            // Streak Leaderboard (No open chat — zero UGC noise)
            VStack(alignment: .leading, spacing: 8) {
                Text("STREAK LEADERBOARD")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                ForEach(Array(club.sortedLeaderboard.enumerated()), id: \.element.id) { index, member in
                    HStack(spacing: 10) {
                        Text("#\(index + 1)")
                            .font(.system(.caption, design: .monospaced, weight: .bold))
                            .foregroundStyle(index == 0 ? FajrTheme.horizonGold : FajrTheme.textMuted)
                            .frame(width: 26, alignment: .leading)

                        Text(member.displayName + (member.isCurrentUser ? " (You)" : ""))
                            .font(.subheadline.weight(member.isCurrentUser ? .bold : .medium))
                            .foregroundStyle(FajrTheme.textPrimary)

                        Spacer()

                        if member.isAwakeToday(todayISO: todayISO) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.emerald)
                        }

                        Label("\(member.currentStreak)d", systemImage: "flame.fill")
                            .font(.system(.caption, design: .monospaced, weight: .bold))
                            .foregroundStyle(FajrTheme.horizonGold)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(18)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.28))
    }

    private var emptyClubCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.3.sequence.fill")
                .font(.largeTitle)
                .foregroundStyle(FajrTheme.horizonGold)
            Text("No 5 AM Club Joined Yet")
                .font(.headline)
                .foregroundStyle(FajrTheme.textPrimary)
            Text("Enter a 6-character code like UNCMSA or DEMO27 above, or create a private circle for your dorm, masjid, or family.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .fajrCard()
    }

    private var msaIftarBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "heart.circle.fill")
                    .foregroundStyle(FajrTheme.emerald)
                Text("20% Ramadan Iftar Fund Share")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FajrTheme.textPrimary)
            }
            Text("University MSA chapters receive a dedicated partner code that attributes FajrClub Pro subscriptions and donates 20% of net proceeds directly to their Ramadan Iftar fund.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)
        }
        .padding(16)
        .fajrCard(accentBorder: FajrTheme.emerald.opacity(0.3))
    }

    private var createClubSheet: some View {
        NavigationStack {
            ZStack {
                FajrDawnCanvas()
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("CLUB NAME")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FajrTheme.textMuted)
                        TextField("e.g. UNC Chapel Hill 5 AM", text: $newClubName)
                            .padding(14)
                            .background(FajrTheme.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(FajrTheme.textPrimary)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("CAMPUS OR MASJID (OPTIONAL)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FajrTheme.textMuted)
                        TextField("e.g. UNC MSA / MCC Charlotte", text: $newClubCampus)
                            .padding(14)
                            .background(FajrTheme.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(FajrTheme.textPrimary)
                    }

                    Text("Generates an instant 6-character uppercase invite code. Zero open chat feeds — pure daily Fajr streak accountability.")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)

                    Button {
                        Task { await createClub() }
                    } label: {
                        Text("Create 5 AM Club")
                    }
                    .buttonStyle(FajrPrimaryButtonStyle())

                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle("New Streak Club")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showCreateSheet = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func submitJoin(code: String) async {
        let normalized = ClubCodeValidator.normalize(code)
        let alreadyMember = appState.clubService.joinedClubs.contains { $0.code == normalized }
        if !alreadyMember && !appState.subscriptionService.isPro && !appState.clubService.joinedClubs.isEmpty {
            appState.presentPaywall(headline: "Join & lead unlimited MSA & friend clubs")
            return
        }
        do {
            let joined = try await appState.clubService.joinClub(
                code: code,
                displayName: appState.preferences.displayName
            )
            feedbackIsError = false
            feedbackMessage = "Joined \(joined.name) (\(joined.code))!"
            joinCodeInput = ""
            HapticEngine.success()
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
            feedbackMessage = "Created \(created.name) — invite code \(created.code)"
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
            // Mirror check-in into local SwiftData prayer log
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
