import Contacts
@preconcurrency import ContactsUI
@preconcurrency import MessageUI
import SwiftData
import SwiftUI
import UIKit

public enum ClubAccessPolicy {
    /// Free users can be in 1 club (either by creating or joining it). Pro unlocks 2+ clubs.
    public static func canCreateClub(isPro: Bool, joinedClubCount: Int) -> Bool {
        isPro || joinedClubCount == 0
    }

    public static func canJoinClub(isPro: Bool, alreadyMember: Bool, joinedClubCount: Int) -> Bool {
        alreadyMember || isPro || joinedClubCount == 0
    }
}

public struct ClubView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    @State private var joinCodeInput = ""
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false
    @State private var showCreateSheet = false
    @State private var showJoinSheet = false
    @State private var isCreatingClub = false
    @State private var isJoiningClub = false
    @State private var selectedClubID: UUID?
    @State private var newClubName = ""
    @State private var newClubCampus = ""
    @State private var copiedCode: String?
    @State private var clubPendingLeave: FajrClubGroup?
    @State private var clubForShareCard: FajrClubGroup?
    @State private var recentlyCreatedClub: FajrClubGroup?
    @State private var contactInvitePresenter = ContactInvitePresenter()

    public init() {}

    private var todayISO: String {
        SharedAlarmStateStore.isoDayString()
    }

    private var activeClub: FajrClubGroup? {
        let clubs = appState.clubService.joinedClubs
        if let selectedClubID, let match = clubs.first(where: { $0.id == selectedClubID }) {
            return match
        }
        return clubs.first
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if let feedbackMessage {
                        feedbackBanner(message: feedbackMessage)
                    }

                    if let club = activeClub {
                        circleSwitcherBar
                        clubSection(club)
                    } else {
                        emptyClubState
                    }

                    Text("MSA and creator partner codes share 20% of net Pro proceeds.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)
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
                Menu {
                    Button {
                        handleCreateCircleTap()
                    } label: {
                        Label("Create a Circle", systemImage: "plus.circle")
                    }

                    Button {
                        handleJoinCircleTap()
                    } label: {
                        Label("Join with Code", systemImage: "person.badge.key")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                }
                .accessibilityLabel("Create or join a circle")
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            createClubSheet
        }
        .sheet(isPresented: $showJoinSheet) {
            joinClubSheet
        }
        .sheet(item: $clubForShareCard) { club in
            ClubShareCardSheet(
                club: club,
                todayISO: todayISO,
                hijriDate: IslamicCalendarHelper.hijriDateString(for: .now, dayOffset: appState.preferences.hijriDayOffset)
            )
        }
        .alert(
            "Leave \(clubPendingLeave?.name ?? "Circle")?",
            isPresented: Binding(
                get: { clubPendingLeave != nil },
                set: { if !$0 { clubPendingLeave = nil } }
            )
        ) {
            Button("Leave Circle", role: .destructive) {
                if let target = clubPendingLeave {
                    clubPendingLeave = nil
                    Task { await leaveClub(target) }
                }
            }
            Button("Cancel", role: .cancel) {
                clubPendingLeave = nil
            }
        } message: {
            Text("Your check-ins and membership for this circle will be removed. You can rejoin anytime with its invite code.")
        }
        .onChange(of: appState.clubService.joinedClubs) { _, clubs in
            if let current = selectedClubID, !clubs.contains(where: { $0.id == current }) {
                selectedClubID = clubs.first?.id
            } else if selectedClubID == nil {
                selectedClubID = clubs.first?.id
            }
        }
    }

    // MARK: - Circle Switcher & Inline Feedback

    private var circleSwitcherBar: some View {
        let clubs = appState.clubService.joinedClubs
        let currentID = activeClub?.id

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(clubs) { club in
                    let isSelected = club.id == currentID
                    let awakeCount = club.awakeCount(todayISO: todayISO)
                    Button {
                        HapticEngine.selection()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                            selectedClubID = club.id
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(club.name)
                                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                .lineLimit(1)
                            Text("\(awakeCount)/\(club.members.count)")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(
                                    isSelected
                                        ? FajrTheme.onAccent.opacity(0.85)
                                        : FajrTheme.textTertiary
                                )
                        }
                        .foregroundStyle(isSelected ? FajrTheme.onAccent : FajrTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? FajrTheme.accent : FajrTheme.surface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(isSelected ? Color.clear : FajrTheme.border, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Menu {
                    Button {
                        handleCreateCircleTap()
                    } label: {
                        Label("Create a Circle", systemImage: "plus.circle")
                    }
                    Button {
                        handleJoinCircleTap()
                    } label: {
                        Label("Join with Code", systemImage: "person.badge.key")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.semibold))
                        Text("Add")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(FajrTheme.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(FajrTheme.surfaceElevated)
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -18)
    }

    private func feedbackBanner(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: feedbackIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(feedbackIsError ? FajrTheme.destructive : FajrTheme.sage)

            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(FajrTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            if let created = recentlyCreatedClub, !feedbackIsError {
                Button("Invite") {
                    inviteContacts(to: created)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FajrTheme.accent)
            }

            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    feedbackMessage = nil
                    recentlyCreatedClub = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FajrTheme.textTertiary)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss message")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(FajrTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    (feedbackIsError ? FajrTheme.destructive : FajrTheme.sage).opacity(0.28),
                    lineWidth: 0.75
                )
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func handleCreateCircleTap() {
        HapticEngine.light()
        feedbackMessage = nil
        if !ClubAccessPolicy.canCreateClub(
            isPro: appState.subscriptionService.isPro,
            joinedClubCount: appState.clubService.joinedClubs.count
        ) {
            appState.presentPaywall(headline: "Create and join multiple Fajr circles.")
        } else {
            showCreateSheet = true
        }
    }

    private func handleJoinCircleTap() {
        HapticEngine.light()
        feedbackMessage = nil
        if !ClubAccessPolicy.canJoinClub(
            isPro: appState.subscriptionService.isPro,
            alreadyMember: false,
            joinedClubCount: appState.clubService.joinedClubs.count
        ) {
            appState.presentPaywall(headline: "Join and create multiple Fajr circles.")
        } else {
            joinCodeInput = ""
            showJoinSheet = true
        }
    }

    // MARK: - Active Circle (Latent-Inspired Witnessed Dawn)

    private func clubSection(_ club: FajrClubGroup) -> some View {
        let awakeCount = club.awakeCount(todayISO: todayISO)
        let total = max(1, club.members.count)
        let progress = min(1, max(0, Double(awakeCount) / Double(total)))
        let allAwake = awakeCount == club.members.count && !club.members.isEmpty
        let currentUserCheckedIn = club.members.first(where: \.isCurrentUser)?.isAwakeToday(todayISO: todayISO) ?? false
        let sortedMembers = club.sortedLeaderboard

        return VStack(alignment: .leading, spacing: 18) {
            // Editorial Circle Header (directly on canvas, zero extra wrapper box)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(club.name)
                        .font(FajrType.editorialTitle)
                        .foregroundStyle(FajrTheme.textPrimary)
                    if !club.campusOrMasjid.isEmpty {
                        Text(club.campusOrMasjid)
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Button {
                        copyClubCode(club.code)
                    } label: {
                        HStack(spacing: 5) {
                            Text(copiedCode == club.code ? "Copied" : club.code)
                                .font(.caption.weight(.semibold).monospacedDigit())
                            Image(systemName: copiedCode == club.code ? "checkmark" : "doc.on.doc")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(copiedCode == club.code ? FajrTheme.sage : FajrTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(FajrTheme.surfaceElevated)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy circle code \(club.code)")

                    Menu {
                        Button {
                            inviteContacts(to: club)
                        } label: {
                            Label("Invite from Contacts", systemImage: "person.crop.circle.badge.plus")
                        }
                        Button {
                            clubForShareCard = club
                        } label: {
                            Label("Share Progress Card", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            copyClubCode(club.code)
                        } label: {
                            Label("Copy Code (\(club.code))", systemImage: "doc.on.doc")
                        }
                        ShareLink(
                            item: ClubInviteMessageBuilder.clubInvite(clubName: club.name, code: club.code)
                        ) {
                            Label("Share Invite Link", systemImage: "link")
                        }
                        Divider()
                        Button(role: .destructive) {
                            clubPendingLeave = club
                        } label: {
                            Label("Leave Circle", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FajrTheme.textSecondary)
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(FajrTheme.surfaceElevated)
                            )
                    }
                    .accessibilityLabel("Circle options")
                }
            }
            .padding(.horizontal, 2)

            // Today's Awakening Hero Card
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(awakeCount)")
                                .font(.system(.title, design: .default, weight: .semibold).monospacedDigit())
                                .foregroundStyle(allAwake ? FajrTheme.sage : FajrTheme.textPrimary)
                            Text("/ \(club.members.count)")
                                .font(.title3.weight(.regular).monospacedDigit())
                                .foregroundStyle(FajrTheme.textTertiary)
                        }
                        Text(allAwake ? "Everyone is up for Fajr" : "awake for Fajr today")
                            .font(.subheadline)
                            .foregroundStyle(allAwake ? FajrTheme.sage : FajrTheme.textSecondary)
                    }

                    Spacer()

                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(allAwake ? FajrTheme.sage : (awakeCount > 0 ? FajrTheme.accent : FajrTheme.textTertiary))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    (allAwake ? FajrTheme.sage : (awakeCount > 0 ? FajrTheme.accent : FajrTheme.textTertiary))
                                        .opacity(0.12)
                                )
                        )
                }

                // Witnessed Dawn Progress Bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(FajrTheme.surfaceElevated)
                        Capsule(style: .continuous)
                            .fill(allAwake ? FajrTheme.sage : FajrTheme.accent)
                            .frame(width: max(progress > 0 ? 10 : 0, geo.size.width * progress))
                            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: progress)
                    }
                }
                .frame(height: 8)
                .accessibilityLabel("\(awakeCount) of \(club.members.count) awake for Fajr today")

                // Primary Check-In + Invite + Share Actions
                HStack(spacing: 10) {
                    Button {
                        Task { await checkInToClub(club) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: currentUserCheckedIn ? "checkmark.circle.fill" : "sunrise")
                                .font(.subheadline.weight(.semibold))
                            Text(currentUserCheckedIn ? "Awake for Fajr" : "I'm Up for Fajr")
                        }
                    }
                    .buttonStyle(
                        FajrPrimaryButtonStyle(
                            tint: currentUserCheckedIn ? FajrTheme.sage.opacity(0.14) : FajrTheme.accent,
                            foreground: currentUserCheckedIn ? FajrTheme.sage : FajrTheme.onAccent
                        )
                    )
                    .disabled(currentUserCheckedIn)

                    Button {
                        HapticEngine.light()
                        inviteContacts(to: club)
                    } label: {
                        Image(systemName: "person.badge.plus")
                            .font(.body)
                            .foregroundStyle(FajrTheme.accent)
                            .frame(width: 48, height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(FajrTheme.surfaceElevated)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Invite contacts to \(club.name)")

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
                    .accessibilityLabel("Share circle card")
                }
            }
            .padding(18)
            .fajrGroup()

            circleRosterSection(club, sortedMembers: sortedMembers)
        }
    }

    private func circleRosterSection(_ club: FajrClubGroup, sortedMembers: [ClubMember]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FajrSectionTitle(
                "Circle",
                trailing: "\(club.members.count) \(club.members.count == 1 ? "member" : "members")"
            )

            VStack(spacing: 0) {
                ForEach(Array(sortedMembers.enumerated()), id: \.element.id) { index, member in
                    circleMemberRow(member, in: club)

                    if index < sortedMembers.count - 1 || club.members.count == 1 {
                        FajrHairline(leadingInset: 68)
                    }
                }

                if club.members.count == 1 {
                    Button {
                        HapticEngine.light()
                        inviteContacts(to: club)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .stroke(FajrTheme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "plus")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(FajrTheme.accent)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Invite friends to \(club.name)")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text("Share code \(club.code) or pick from Contacts")
                                    .font(.caption)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FajrTheme.textTertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .fajrGroup()
        }
    }

    private func circleMemberRow(_ member: ClubMember, in club: FajrClubGroup) -> some View {
        let awake = member.isAwakeToday(todayISO: todayISO)

        return HStack(spacing: 12) {
            // Avatar with witnessed dawn ring
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(awake ? FajrTheme.sage.opacity(0.14) : FajrTheme.surfaceElevated)
                        .frame(width: 40, height: 40)
                    Circle()
                        .stroke(awake ? FajrTheme.sage : FajrTheme.border, lineWidth: awake ? 1.75 : 0.75)
                        .frame(width: 40, height: 40)
                    Text(initials(for: member.displayName))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(awake ? FajrTheme.sage : FajrTheme.textSecondary)
                }

                if awake {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(FajrTheme.sage)
                        .background(
                            Circle()
                                .fill(FajrTheme.surface)
                                .frame(width: 14, height: 14)
                        )
                        .offset(x: 2, y: 2)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(member.displayName)
                        .font(.subheadline.weight(member.isCurrentUser ? .semibold : .medium))
                        .foregroundStyle(FajrTheme.textPrimary)
                        .lineLimit(1)

                    if member.isCurrentUser {
                        Text("You")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(FajrTheme.textTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(FajrTheme.surfaceElevated)
                            )
                    }
                }

                Text(awake ? "Awake for Fajr" : "Waiting for check-in")
                    .font(.caption)
                    .foregroundStyle(awake ? FajrTheme.sage : FajrTheme.textTertiary)
            }

            Spacer(minLength: 6)

            if !awake && !member.isCurrentUser {
                Button {
                    HapticEngine.light()
                    nudgeMember(member, in: club)
                } label: {
                    Text("Nudge")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(FajrTheme.accent.opacity(0.11))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Nudge \(member.displayName) for Fajr")
            }

            HStack(spacing: 3) {
                Image(systemName: member.currentStreak > 0 ? "flame.fill" : "flame")
                    .font(.caption2)
                    .foregroundStyle(member.currentStreak > 0 ? FajrTheme.accent : FajrTheme.textTertiary)
                Text("\(member.currentStreak)d")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(member.currentStreak > 0 ? FajrTheme.textPrimary : FajrTheme.textTertiary)
            }
            .frame(minWidth: 42, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var emptyClubState: some View {
        VStack(spacing: 24) {
            // Minimal Dawn Circle emblem (pure geometry, zero clutter)
            HStack(spacing: -12) {
                Circle()
                    .fill(FajrTheme.surfaceElevated)
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .stroke(FajrTheme.canvas, lineWidth: 3)
                    )
                    .overlay(
                        Circle()
                            .stroke(FajrTheme.border, lineWidth: 0.75)
                    )

                ZStack {
                    Circle()
                        .fill(FajrTheme.accent.opacity(0.14))
                        .frame(width: 60, height: 60)
                    Circle()
                        .stroke(FajrTheme.canvas, lineWidth: 3)
                        .frame(width: 60, height: 60)
                    Circle()
                        .stroke(FajrTheme.accent, lineWidth: 1.5)
                        .frame(width: 60, height: 60)
                    Image(systemName: "sunrise")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(FajrTheme.accent)
                }
                .zIndex(1)

                Circle()
                    .fill(FajrTheme.sage.opacity(0.14))
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .stroke(FajrTheme.canvas, lineWidth: 3)
                    )
                    .overlay(
                        Circle()
                            .stroke(FajrTheme.sage.opacity(0.5), lineWidth: 1)
                    )
            }
            .padding(.top, 28)

            VStack(spacing: 8) {
                Text("Wake up together.")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.textPrimary)

                Text("Start a private Fajr circle with friends, family, or your MSA. One quiet check-in each dawn, zero chat clutter. Your first circle is free.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }

            VStack(spacing: 10) {
                Button {
                    handleCreateCircleTap()
                } label: {
                    Text("Create a Circle")
                }
                .buttonStyle(FajrPrimaryButtonStyle())

                Button {
                    handleJoinCircleTap()
                } label: {
                    Text("Join with a Code")
                }
                .buttonStyle(FajrSecondaryButtonStyle())
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
    }

    private var createClubSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Circle Name", text: $newClubName)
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
                        HStack(spacing: 8) {
                            if isCreatingClub {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(FajrTheme.accent)
                            }
                            Text(isCreatingClub ? "Creating..." : "Create Circle")
                        }
                        .frame(maxWidth: .infinity)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                    }
                    .disabled(isCreatingClub || newClubName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .listRowBackground(FajrTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FajrDawnCanvas())
            .navigationTitle("New Circle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showCreateSheet = false }
                        .disabled(isCreatingClub)
                }
            }
            .interactiveDismissDisabled(isCreatingClub)
        }
        .presentationDetents([.medium])
    }

    private var joinClubSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("6-character code (e.g. UNCMSA)", text: $joinCodeInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(FajrType.code)
                        .listRowBackground(FajrTheme.surface)
                } footer: {
                    Text("Ask a friend, family member, or MSA organizer for their 6-character circle code.")
                }

                if let feedbackMessage, feedbackIsError {
                    Section {
                        Text(feedbackMessage)
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.destructive)
                            .listRowBackground(FajrTheme.surface)
                    }
                }

                Section {
                    Button {
                        Task { await submitJoin(code: joinCodeInput) }
                    } label: {
                        HStack(spacing: 8) {
                            if isJoiningClub {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(FajrTheme.accent)
                            }
                            Text(isJoiningClub ? "Joining..." : "Join Circle")
                        }
                        .frame(maxWidth: .infinity)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                    }
                    .disabled(isJoiningClub || joinCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .listRowBackground(FajrTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FajrDawnCanvas())
            .navigationTitle("Join Circle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showJoinSheet = false }
                        .disabled(isJoiningClub)
                }
            }
            .interactiveDismissDisabled(isJoiningClub)
        }
        .presentationDetents([.medium])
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
        guard !isJoiningClub else { return }
        let normalized = ClubCodeValidator.normalize(code)
        let alreadyMember = appState.clubService.joinedClubs.contains { $0.code == normalized }
        if !ClubAccessPolicy.canJoinClub(
            isPro: appState.subscriptionService.isPro,
            alreadyMember: alreadyMember,
            joinedClubCount: appState.clubService.joinedClubs.count
        ) {
            showJoinSheet = false
            appState.presentPaywall(headline: "Join and create multiple Fajr clubs.")
            return
        }
        isJoiningClub = true
        defer { isJoiningClub = false }
        do {
            let joined = try await appState.clubService.joinClub(
                code: code,
                displayName: appState.preferences.displayName
            )
            selectedClubID = joined.id
            showJoinSheet = false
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
        guard !isCreatingClub else { return }
        if !ClubAccessPolicy.canCreateClub(
            isPro: appState.subscriptionService.isPro,
            joinedClubCount: appState.clubService.joinedClubs.count
        ) {
            showCreateSheet = false
            appState.presentPaywall(headline: "Create and join multiple Fajr clubs.")
            return
        }
        isCreatingClub = true
        defer { isCreatingClub = false }
        do {
            let created = try await appState.clubService.createClub(
                name: newClubName,
                campusOrMasjid: newClubCampus,
                displayName: appState.preferences.displayName
            )
            selectedClubID = created.id
            newClubName = ""
            newClubCampus = ""
            showCreateSheet = false
            recentlyCreatedClub = created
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
            if recentlyCreatedClub?.id == club.id {
                recentlyCreatedClub = nil
            }
            HapticEngine.light()
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
            HapticEngine.warning()
        }
    }

    private func nudgeMember(_ member: ClubMember, in club: FajrClubGroup) {
        let message = ClubInviteMessageBuilder.nudgeMessage(
            friendName: member.displayName,
            clubName: club.name
        )
        contactInvitePresenter.startInvite(messageBody: message) { outcome in
            switch outcome {
            case .sent:
                feedbackIsError = false
                feedbackMessage = "Sent a Fajr nudge for \(firstWord(member.displayName))."
                HapticEngine.success()
            case .copiedFallback:
                feedbackIsError = false
                feedbackMessage = "Fajr nudge copied. Paste in Messages to send."
                HapticEngine.light()
            case .failed(let reason):
                feedbackIsError = true
                feedbackMessage = reason
                HapticEngine.warning()
            case .cancelled:
                break
            }
        }
    }

    private func inviteContacts(to club: FajrClubGroup) {
        let message = ClubInviteMessageBuilder.clubInvite(clubName: club.name, code: club.code)
        contactInvitePresenter.startInvite(messageBody: message) { outcome in
            switch outcome {
            case .sent(let count):
                feedbackIsError = false
                feedbackMessage = "Sent \(club.name) invite to \(count) \(count == 1 ? "contact" : "contacts")."
                HapticEngine.success()
            case .copiedFallback(let count):
                feedbackIsError = false
                feedbackMessage = "Invite copied for \(count) \(count == 1 ? "contact" : "contacts"). Paste in Messages to send."
                HapticEngine.light()
            case .failed(let reason):
                feedbackIsError = true
                feedbackMessage = reason
                HapticEngine.warning()
            case .cancelled:
                break
            }
        }
    }
}

private struct ClubShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss

    let club: FajrClubGroup
    let todayISO: String
    let hijriDate: String

    @State private var contactInvitePresenter = ContactInvitePresenter()
    @State private var inviteNote: String?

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

                Button {
                    HapticEngine.light()
                    let body = ClubInviteMessageBuilder.clubInvite(clubName: club.name, code: club.code)
                    contactInvitePresenter.startInvite(messageBody: body) { outcome in
                        switch outcome {
                        case .sent(let count):
                            inviteNote = "Invite sent to \(count) \(count == 1 ? "contact" : "contacts")."
                            HapticEngine.success()
                        case .copiedFallback(let count):
                            inviteNote = "Invite copied for \(count) \(count == 1 ? "contact" : "contacts"). Paste in Messages."
                            HapticEngine.light()
                        case .failed(let reason):
                            inviteNote = reason
                        case .cancelled:
                            break
                        }
                    }
                } label: {
                    Label("Invite from Contacts", systemImage: "person.crop.circle.badge.plus")
                }
                .buttonStyle(FajrSecondaryButtonStyle())

                ShareLink(
                    item: ClubInviteMessageBuilder.clubInvite(clubName: club.name, code: club.code)
                ) {
                    Text("Share Text Invite")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .padding(.top, 2)

                if let inviteNote {
                    Text(inviteNote)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.sage)
                        .multilineTextAlignment(.center)
                }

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

// MARK: - Privacy-Safe Native Contact Picker + Messages Invite Flow

public enum ClubInviteMessageBuilder {
    public static func clubInvite(clubName: String, code: String) -> String {
        let cleanName = clubName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = ClubCodeValidator.normalize(code)
        let display = cleanName.isEmpty ? "my FajrClub circle" : "\(cleanName) on FajrClub"
        return "Join \(display) so we can keep each other awake for Fajr. Use invite code \(cleanCode): \(AppConstants.Legal.websiteURL.absoluteString)"
    }

    public static func generalAppInvite(senderName: String = "") -> String {
        let clean = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty {
            return "Wake up for Fajr with me on FajrClub. Download here: \(AppConstants.Legal.websiteURL.absoluteString)"
        }
        return "Join \(clean) on FajrClub so we can stay consistent with Fajr: \(AppConstants.Legal.websiteURL.absoluteString)"
    }

    public static func nudgeMessage(friendName: String, clubName: String) -> String {
        let first = friendName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
            .first
            .map(String.init) ?? ""
        let cleanClub = clubName.trimmingCharacters(in: .whitespacesAndNewlines)
        let greeting = first.isEmpty ? "Assalamu alaikum!" : "Assalamu alaikum \(first)!"
        if cleanClub.isEmpty {
            return "\(greeting) Time to wake up for Fajr. Check in on FajrClub when you're up."
        }
        return "\(greeting) Time for Fajr. \(cleanClub) is waking up on FajrClub, check in when you're up."
    }

    /// Extracts deduplicated, trimmed phone numbers from selected system contacts.
    public static func extractPhoneNumbers(from rawStrings: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in rawStrings {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let digitsKey = trimmed.filter { $0.isNumber || $0 == "+" }
            guard !digitsKey.isEmpty, !seen.contains(digitsKey) else { continue }
            seen.insert(digitsKey)
            result.append(trimmed)
        }
        return result
    }
}

public enum ContactInviteOutcome: Sendable {
    case sent(Int)
    case copiedFallback(Int)
    case failed(String)
    case cancelled
}

/// Presents Apple's out-of-process `CNContactPickerViewController` (zero Contacts permission
/// required — only tapped contacts are returned) and immediately forwards selected recipients
/// into a pre-filled `MFMessageComposeViewController` sheet.
@MainActor
public final class ContactInvitePresenter: NSObject, CNContactPickerDelegate, MFMessageComposeViewControllerDelegate {
    private var pendingMessageBody: String = ""
    private var pendingRecipientCount: Int = 0
    private var onComplete: ((ContactInviteOutcome) -> Void)?

    public func startInvite(
        messageBody: String,
        completion: @escaping (ContactInviteOutcome) -> Void
    ) {
        guard let host = Self.topViewController() else {
            completion(.failed("Unable to open Contacts right now."))
            return
        }

        pendingMessageBody = messageBody
        pendingRecipientCount = 0
        onComplete = completion

        let picker = CNContactPickerViewController()
        picker.delegate = self
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        picker.displayedPropertyKeys = [
            CNContactGivenNameKey,
            CNContactFamilyNameKey,
            CNContactPhoneNumbersKey
        ]
        host.present(picker, animated: true)
    }

    nonisolated public func contactPicker(
        _ picker: CNContactPickerViewController,
        didSelect contacts: [CNContact]
    ) {
        let rawNumbers = contacts.compactMap { $0.phoneNumbers.first?.value.stringValue }
        let uniqueNumbers = ClubInviteMessageBuilder.extractPhoneNumbers(from: rawNumbers)

        Task { @MainActor [weak self] in
            guard let self else { return }
            guard !uniqueNumbers.isEmpty else {
                self.finish(.failed("No phone numbers were found on the selected contacts."))
                return
            }
            self.pendingRecipientCount = uniqueNumbers.count
            await self.presentMessageComposerAfterPickerDismisses(recipients: uniqueNumbers)
        }
    }

    nonisolated public func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        Task { @MainActor [weak self] in
            self?.finish(.cancelled)
        }
    }

    nonisolated public func messageComposeViewController(
        _ controller: MFMessageComposeViewController,
        didFinishWith result: MessageComposeResult
    ) {
        MainActor.assumeIsolated {
            controller.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                switch result {
                case .sent:
                    self.finish(.sent(max(1, self.pendingRecipientCount)))
                case .cancelled:
                    self.finish(.cancelled)
                case .failed:
                    self.finish(.failed("Could not send invite. Try Share Invite instead."))
                @unknown default:
                    self.finish(.cancelled)
                }
            }
        }
    }

    private func presentMessageComposerAfterPickerDismisses(recipients: [String]) async {
        // Wait cleanly for CNContactPickerViewController's system dismissal animation to settle.
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(80))
            if let top = Self.topViewController(), !(top is CNContactPickerViewController) {
                break
            }
        }

        guard MFMessageComposeViewController.canSendText() else {
            UIPasteboard.general.string = pendingMessageBody
            finish(.copiedFallback(recipients.count))
            return
        }

        guard let host = Self.topViewController() else {
            UIPasteboard.general.string = pendingMessageBody
            finish(.copiedFallback(recipients.count))
            return
        }

        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = self
        composer.recipients = recipients
        composer.body = pendingMessageBody
        host.present(composer, animated: true)
    }

    private func finish(_ outcome: ContactInviteOutcome) {
        let handler = onComplete
        onComplete = nil
        handler?(outcome)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
        let root = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController
            ?? scenes.flatMap(\.windows).first?.rootViewController

        var current = root
        while let presented = current?.presentedViewController, !presented.isBeingDismissed {
            current = presented
        }
        return current
    }
}
