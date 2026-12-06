import SwiftData
import SwiftUI

public struct TodayView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    public init() {}

    private var todayISO: String {
        SharedAlarmStateStore.isoDayString()
    }

    private var todayLog: DailyPrayerLog? {
        logs.first { $0.dateISO == todayISO }
    }

    private var fajrStreak: Int {
        let map = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        return StreakCalculator.currentFajrStreak(
            logsByISO: map,
            allowWeeklyFreeze: appState.streakFreezeActive
        )
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                let now = context.date
                let activeDayKey = SharedAlarmStateStore.isoDayString(for: now)
                let nextEntry = appState.todaySchedule.nextPrayer(after: now)
                    ?? PrayerEntry(prayer: .fajr, time: appState.tomorrowSchedule.fajr)
                let ramadan = appState.engine.ramadanCountdown(
                    at: now,
                    today: appState.todaySchedule,
                    tomorrow: appState.tomorrowSchedule
                )

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        headerStrip
                        heroCountdownCard(now: now, nextEntry: nextEntry)
                        quickActionPills
                        if let liveNote = appState.liveActivityService.statusMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundStyle(FajrTheme.horizonGold)
                                Text(liveNote)
                                    .font(.caption)
                                    .foregroundStyle(FajrTheme.textSecondary)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .fajrCard()
                        }
                        focusShieldQuickCard
                        if appState.preferences.ramadanModeEnabled {
                            ramadanBanner(now: now, ramadan: ramadan)
                        }
                        dailyPrayersSection(nextEntry: nextEntry)
                        nightMarkersRow
                        disclaimerFooter
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .onChange(of: activeDayKey) { _, _ in
                    appState.recalculateSchedule(now: now)
                    Task {
                        await appState.syncAlarms()
                        await appState.syncNotifications()
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                HStack(spacing: 6) {
                    Image(systemName: "moon.stars.fill")
                        .foregroundStyle(FajrTheme.horizonGold)
                    Text("FajrClub")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 8) {
                    FajrStatusPill("\(fajrStreak)d Fajr", systemImage: "flame.fill", tint: FajrTheme.horizonGold)
                    if !appState.subscriptionService.isPro {
                        Button {
                            appState.presentPaywall()
                        } label: {
                            Text("PRO")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(FajrTheme.obsidian)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(FajrTheme.goldGradient)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
    }

    private var headerStrip: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.textSecondary)
                HStack(spacing: 5) {
                    Image(systemName: "location.fill")
                        .font(.caption2)
                        .foregroundStyle(FajrTheme.emerald)
                    Text(appState.todaySchedule.location.cityName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("• \(appState.todaySchedule.method.shortName)")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textMuted)
                }
            }
            Spacer()
            Text("\(todayLog?.completedCount ?? 0)/5 prayed")
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.emerald)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(FajrTheme.emerald.opacity(0.12))
                .clipShape(Capsule())
        }
    }

    private func heroCountdownCard(now: Date, nextEntry: PrayerEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                FajrStatusPill("UP NEXT", systemImage: nextEntry.prayer.sfSymbol, tint: FajrTheme.horizonGold)
                Spacer()
                Text(nextEntry.prayer.arabicName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(FajrTheme.horizonGoldSoft)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(nextEntry.prayer.displayName)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(FajrTheme.textPrimary)
                Spacer()
                Text(FajrDateFormatting.timeString(nextEntry.time))
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundStyle(FajrTheme.horizonGold)
            }

            HStack(spacing: 8) {
                Image(systemName: "hourglass")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)
                Text("In \(FajrDateFormatting.countdownString(from: now, to: nextEntry.time))")
                    .font(.system(.title3, design: .monospaced, weight: .semibold))
                    .foregroundStyle(FajrTheme.textPrimary)
                Spacer()
                Text("Sunrise \(FajrDateFormatting.timeString(appState.todaySchedule.sunrise))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FajrTheme.textSecondary)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(FajrTheme.heroDawnGradient)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(FajrTheme.horizonGold.opacity(0.32), lineWidth: 1)
        )
    }

    private var quickActionPills: some View {
        HStack(spacing: 10) {
            // Fajr Alarm Quick Pill
            Button {
                HapticEngine.light()
                appState.selectedTab = .alarm
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: appState.preferences.fajrAlarmEnabled ? "alarm.waves.left.and.right.fill" : "alarm")
                        .foregroundStyle(appState.preferences.fajrAlarmEnabled ? FajrTheme.horizonGold : FajrTheme.textMuted)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(appState.preferences.fajrAlarmEnabled ? "Fajr Armed" : "Alarm Off")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(FajrDateFormatting.timeString(appState.alarmService.nextArmedFajrTime ?? appState.tomorrowSchedule.fajr))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                }
                .padding(12)
                .fajrCard(elevated: true)
            }
            .buttonStyle(.plain)

            // 1-Tap Live Activity Toggle
            Button {
                HapticEngine.medium()
                Task {
                    await appState.toggleLiveActivity(fajrStreak: fajrStreak)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: appState.liveActivityService.isActive ? "platter.filled.top.iphone" : "rectangle.inset.filled.and.person.filled")
                        .foregroundStyle(appState.liveActivityService.isActive ? FajrTheme.emerald : FajrTheme.horizonGold)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(appState.liveActivityService.isActive ? "Live Active" : "Live Activity")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FajrTheme.textPrimary)
                            if !appState.subscriptionService.isPro && !appState.liveActivityService.isActive {
                                Text("PRO")
                                    .font(.system(size: 8, weight: .heavy))
                                    .foregroundStyle(FajrTheme.obsidian)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(FajrTheme.horizonGold)
                                    .clipShape(Capsule())
                            }
                        }
                        Text(appState.liveActivityService.isActive ? "Tap to end" : "Dynamic Island")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                }
                .padding(12)
                .fajrCard(
                    elevated: true,
                    accentBorder: appState.liveActivityService.isActive ? FajrTheme.emerald.opacity(0.55) : nil
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var focusShieldQuickCard: some View {
        let shield = appState.focusShieldService
        return Button {
            HapticEngine.light()
            appState.showFocusShieldSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: shield.isShieldEngaged ? "lock.shield.fill" : "shield.lefthalf.filled")
                    .font(.title3)
                    .foregroundStyle(shield.isShieldEngaged ? FajrTheme.horizonGold : FajrTheme.emerald)
                VStack(alignment: .leading, spacing: 2) {
                    Text(shield.isShieldEngaged
                         ? (shield.activeReason?.shieldTitle ?? "Salah Shield Active")
                         : "Salah & Pre-Fajr Focus Shield")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text(shield.isShieldEngaged
                         ? "Tap to check in or lift your shield"
                         : (shield.activeScheduleCount > 0
                            ? "\(shield.activeScheduleCount) automatic focus windows armed • \(shield.selectionSummary.totalCount) selected"
                            : "Block doomscrolling before Fajr & during Salah (1 app Free)"))
                        .font(.caption2)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
            }
            .padding(14)
            .fajrCard(
                elevated: shield.isShieldEngaged,
                accentBorder: shield.isShieldEngaged ? FajrTheme.horizonGold.opacity(0.6) : FajrTheme.emerald.opacity(0.28)
            )
        }
        .buttonStyle(.plain)
    }

    private func ramadanBanner(now: Date, ramadan: RamadanCountdownState) -> some View {
        let progress = ramadan.progress(at: now)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(ramadan.phase.label, systemImage: ramadan.phase.sfSymbol)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FajrTheme.textPrimary)
                Spacer()
                if let day = ramadan.ramadanDayNumber {
                    FajrStatusPill("Ramadan Day \(day)", systemImage: "moon.fill", tint: FajrTheme.emerald)
                } else {
                    FajrStatusPill("\(ramadan.daysUntilRamadan2027)d to Ramadan '27", systemImage: "calendar", tint: FajrTheme.emerald)
                }
            }

            ProgressView(value: progress)
                .tint(FajrTheme.emerald)

            HStack {
                Text("\(FajrDateFormatting.countdownString(from: now, to: ramadan.windowEnd)) remaining")
                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                    .foregroundStyle(FajrTheme.emerald)
                Spacer()
                Text("Ends \(FajrDateFormatting.timeString(ramadan.windowEnd))")
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
        }
        .padding(16)
        .fajrCard(accentBorder: FajrTheme.emerald.opacity(0.30))
    }

    private func dailyPrayersSection(nextEntry: PrayerEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TODAY'S 5 PRAYERS")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)
                Spacer()
                Text("Tap to log Salah")
                    .font(.caption2)
                    .foregroundStyle(FajrTheme.textMuted)
            }

            VStack(spacing: 8) {
                ForEach(appState.todaySchedule.entries) { entry in
                    let isDone = todayLog?.isCompleted(entry.prayer) ?? false
                    let isNext = entry.prayer == nextEntry.prayer && entry.time == nextEntry.time
                    Button {
                        togglePrayer(entry.prayer)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isDone ? FajrTheme.emerald : (isNext ? FajrTheme.horizonGold : FajrTheme.textMuted))

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(entry.prayer.displayName)
                                        .font(.headline)
                                        .foregroundStyle(FajrTheme.textPrimary)
                                    Text(entry.prayer.arabicName)
                                        .font(.caption)
                                        .foregroundStyle(FajrTheme.textSecondary)
                                    if isNext {
                                        Text("NEXT")
                                            .font(.system(size: 9, weight: .heavy))
                                            .foregroundStyle(FajrTheme.obsidian)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(FajrTheme.horizonGold)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(entry.prayer.tagline)
                                    .font(.caption2)
                                    .foregroundStyle(FajrTheme.textMuted)
                            }

                            Spacer()

                            Text(FajrDateFormatting.timeString(entry.time))
                                .font(.system(.body, design: .monospaced, weight: .bold))
                                .foregroundStyle(isDone ? FajrTheme.emerald : (isNext ? FajrTheme.horizonGold : FajrTheme.textPrimary))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .fajrCard(
                            elevated: isNext,
                            accentBorder: isDone
                                ? FajrTheme.emerald.opacity(0.45)
                                : (isNext ? FajrTheme.horizonGold.opacity(0.50) : nil)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var nightMarkersRow: some View {
        HStack(spacing: 10) {
            markerCard(title: "Dhuha", value: FajrDateFormatting.timeString(appState.todaySchedule.dhuha), icon: "sun.and.horizon")
            markerCard(title: "Midnight", value: FajrDateFormatting.timeString(appState.todaySchedule.midnight), icon: "moon.zzz.fill")
            markerCard(title: "Last Third", value: FajrDateFormatting.timeString(appState.todaySchedule.lastThirdOfNight), icon: "sparkles")
        }
    }

    private func markerCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(FajrTheme.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.system(.subheadline, design: .monospaced, weight: .bold))
                .foregroundStyle(FajrTheme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .fajrCard()
    }

    private var disclaimerFooter: some View {
        Text("Astronomical calculations computed 100% locally (\(appState.todaySchedule.method.displayName)). Confirm local masjid iqamah & moon sighting announcements.")
            .font(.caption2)
            .foregroundStyle(FajrTheme.textMuted)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
    }

    private func togglePrayer(_ prayer: Prayer) {
        HapticEngine.medium()
        let log: DailyPrayerLog
        if let existing = todayLog {
            log = existing
        } else {
            let created = DailyPrayerLog(dateISO: todayISO, date: .now)
            modelContext.insert(created)
            log = created
        }
        let nextValue = !log.isCompleted(prayer)
        log.setCompleted(prayer, nextValue)
        try? modelContext.save()

        if nextValue {
            appState.focusShieldService.liftAfterPrayerCheckInIfAllowed()
        }

        if prayer == .fajr && nextValue {
            HapticEngine.success()
            Task {
                for club in appState.clubService.joinedClubs {
                    try? await appState.clubService.recordFajrCheckIn(clubID: club.id, localDateISO: todayISO)
                }
            }
        }

        var map = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        map[todayISO] = log
        let updatedStreak = StreakCalculator.currentFajrStreak(
            logsByISO: map,
            allowWeeklyFreeze: appState.streakFreezeActive
        )
        appState.persistWidgetSnapshot(
            completedPrayersToday: log.completedPrayers,
            fajrStreak: updatedStreak
        )
        Task {
            await appState.refreshLiveActivityIfRunning(fajrStreak: updatedStreak)
        }
    }
}
