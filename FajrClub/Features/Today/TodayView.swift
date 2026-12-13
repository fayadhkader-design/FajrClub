import SwiftData
import SwiftUI

public struct TodayView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    @AppStorage("fajrclub.widgetTipDismissed.v1") private var widgetTipDismissed = false
    @State private var showStreakShareSheet = false
    @State private var showWidgetGuideSheet = false

    public init() {}

    private var todayISO: String {
        SharedAlarmStateStore.isoDayString()
    }

    private var todayLog: DailyPrayerLog? {
        logs.first { $0.dateISO == todayISO }
    }

    private var logsByISO: [String: DailyPrayerLog] {
        Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
    }

    private var fajrStreak: Int {
        StreakCalculator.currentFajrStreak(
            logsByISO: logsByISO,
            allowWeeklyFreeze: appState.streakFreezeActive
        )
    }

    private var longestFajrStreak: Int {
        StreakCalculator.longestFajrStreak(logs: logs)
    }

    private var recentSevenFajrDays: [RecentFajrDay] {
        StreakCalculator.recentSevenDays(logsByISO: logsByISO)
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
                    VStack(alignment: .leading, spacing: 18) {
                        dawnHeader(now: now, nextEntry: nextEntry)

                        fajrStreakCard

                        prayerLedger(nextEntry: nextEntry)

                        if IslamicCalendarHelper.isFriday(now) {
                            jumuahKahfStrip
                        }

                        if appState.preferences.ramadanModeEnabled {
                            ramadanStrip(now: now, ramadan: ramadan)
                        } else if let sunnahNote = sunnahFastCue(for: now) {
                            sunnahFastStrip(sunnahNote)
                        }

                        quickControlsGroup

                        if !widgetTipDismissed {
                            widgetSetupTipRow
                        }

                        if let liveNote = appState.liveActivityService.statusMessage {
                            Text(liveNote)
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                                .padding(.horizontal, 4)
                        }

                        nightTimesStrip

                        disclaimerFooter
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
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
        .navigationTitle("Today")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 14) {
                    Button {
                        HapticEngine.light()
                        appState.openStreakHistory()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: fajrStreak > 0 ? "flame.fill" : "flame")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(fajrStreak > 0 ? FajrTheme.accent : FajrTheme.textTertiary)
                            Text("\(fajrStreak)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(FajrTheme.textPrimary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(fajrStreak) day Fajr streak, open 30-day log")

                    if !appState.subscriptionService.isPro {
                        Button("Pro") {
                            appState.presentPaywall()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                    }
                }
            }
        }
        .sheet(isPresented: $showStreakShareSheet) {
            FajrStreakShareCardSheet(
                displayName: appState.preferences.displayName,
                cityName: appState.todaySchedule.location.cityName,
                hijriDate: IslamicCalendarHelper.hijriDateString(
                    for: .now,
                    dayOffset: appState.preferences.hijriDayOffset
                ),
                currentStreak: fajrStreak,
                longestStreak: longestFajrStreak,
                recentDays: recentSevenFajrDays
            )
        }
        .sheet(isPresented: $showWidgetGuideSheet) {
            WidgetSetupGuideSheet(
                nextPrayerName: appState.nextPrayer.prayer.displayName,
                nextPrayerTime: FajrDateFormatting.timeString(appState.nextPrayer.time),
                fajrStreak: fajrStreak
            ) {
                widgetTipDismissed = true
            }
        }
    }

    // MARK: - Dawn Header & Horizon Arc

    private func dawnHeader(now: Date, nextEntry: PrayerEntry) -> some View {
        let hijriText = IslamicCalendarHelper.hijriDateString(
            for: now,
            dayOffset: appState.preferences.hijriDayOffset
        )
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(appState.todaySchedule.location.cityName) · \(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))")
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textSecondary)
                        .lineLimit(1)
                    Text(
                        appState.preferences.excusedModeEnabled
                            ? "\(hijriText) · Streak paused"
                            : hijriText
                    )
                    .font(.caption)
                    .foregroundStyle(appState.preferences.excusedModeEnabled ? FajrTheme.shieldSlate : FajrTheme.textTertiary)
                }
                Spacer()
                Text("\(todayLog?.completedCount ?? 0) of 5")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(FajrTheme.textTertiary)
            }

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nextEntry.prayer.displayName)
                            .font(FajrType.heroPrayer)
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text(nextEntry.prayer.arabicName)
                            .font(.subheadline)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text(FajrDateFormatting.timeString(nextEntry.time))
                            .font(FajrType.heroTime)
                            .foregroundStyle(FajrTheme.accent)
                        Text("in \(FajrDateFormatting.countdownString(from: now, to: nextEntry.time))")
                            .font(.footnote.weight(.medium).monospacedDigit())
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }

                DawnHorizonArc(now: now, schedule: appState.todaySchedule)

                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "sunrise")
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textTertiary)
                        Text("Fajr \(FajrDateFormatting.timeString(appState.todaySchedule.fajr))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Text("Sunrise \(FajrDateFormatting.timeString(appState.todaySchedule.sunrise))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(FajrTheme.textSecondary)
                        Image(systemName: "sun.horizon")
                            .font(.caption)
                            .foregroundStyle(FajrTheme.textTertiary)
                    }
                }
            }
            .padding(20)
            .fajrGroup()
        }
    }

    // MARK: - 7-Day Fajr Streak Card (Always Visible, Taps to 30-Day Log)

    private var fajrStreakCard: some View {
        let days = recentSevenFajrDays
        let trailingMeta: String = {
            if appState.preferences.excusedModeEnabled {
                return "Paused"
            }
            if fajrStreak == 0 {
                return "30-Day Log"
            }
            if longestFajrStreak > fajrStreak {
                return "Best \(longestFajrStreak)d"
            }
            return "Personal best"
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Button {
                    HapticEngine.light()
                    appState.openStreakHistory()
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: fajrStreak > 0 ? "flame.fill" : "flame")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(fajrStreak > 0 ? FajrTheme.accent : FajrTheme.textTertiary)
                        Text(fajrStreak == 1 ? "1-Day Fajr Streak" : "\(fajrStreak)-Day Fajr Streak")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(FajrTheme.textPrimary)
                            .lineLimit(1)

                        Spacer()

                        HStack(spacing: 4) {
                            Text(trailingMeta)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(FajrTheme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FajrTheme.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    HapticEngine.light()
                    showStreakShareSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FajrTheme.accent)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(FajrTheme.accent.opacity(0.11))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share Fajr streak card")
            }

            Button {
                HapticEngine.light()
                appState.openStreakHistory()
            } label: {
                HStack(spacing: 0) {
                    ForEach(days) { day in
                        VStack(spacing: 4) {
                            ZStack {
                                Circle()
                                    .fill(
                                        day.isCompleted
                                            ? FajrTheme.sage
                                            : (day.isExcused ? FajrTheme.shieldSlate.opacity(0.28) : FajrTheme.surfaceElevated)
                                    )
                                    .frame(width: 24, height: 24)

                                if day.isToday && !day.isCompleted {
                                    Circle()
                                        .stroke(FajrTheme.accent, lineWidth: 1.4)
                                        .frame(width: 24, height: 24)
                                }

                                if day.isCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                } else if day.isExcused {
                                    Circle()
                                        .fill(FajrTheme.shieldSlate)
                                        .frame(width: 6, height: 6)
                                }
                            }

                            Text(day.weekdayInitial)
                                .font(.caption2.weight(day.isToday ? .semibold : .regular))
                                .foregroundStyle(day.isToday ? FajrTheme.accent : FajrTheme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .fajrGroup()
        .accessibilityElement(children: .contain)
    }

    // MARK: - Ramadan Progress Strip

    private func ramadanStrip(now: Date, ramadan: RamadanCountdownState) -> some View {
        let progress = ramadan.progress(at: now)
        return VStack(alignment: .leading, spacing: 10) {
            if let day = ramadan.ramadanDayNumber {
                HStack(alignment: .firstTextBaseline) {
                    Label(ramadan.phase.label, systemImage: ramadan.phase.sfSymbol)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.textPrimary)
                    Spacer()
                    Text("Day \(day)")
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(FajrTheme.sage)
                }

                ProgressView(value: progress)
                    .tint(FajrTheme.sage)

                HStack {
                    Text("\(FajrDateFormatting.countdownString(from: now, to: ramadan.windowEnd)) left")
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(FajrTheme.sage)
                    Spacer()
                    Text("Ends \(FajrDateFormatting.timeString(ramadan.windowEnd))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(FajrTheme.textSecondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Label("Ramadan", systemImage: "moon.haze")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        Text("In \(ramadan.daysUntilRamadan2027) days")
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(FajrTheme.sage)
                    }

                    if let sunnahNote = sunnahFastCue(for: now) {
                        FajrHairline()
                        HStack {
                            Text(sunnahNote)
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                            Spacer()
                        }
                    }
                }
            }
        }
        .padding(16)
        .fajrGroup()
    }

    private var jumuahKahfStrip: some View {
        let done = todayLog?.surahKahfCompleted ?? false
        return Button {
            toggleSurahKahf()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.light))
                    .foregroundStyle(done ? FajrTheme.sage : FajrTheme.accent)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Jumu'ah · Surah Al-Kahf")
                        .font(.body)
                        .foregroundStyle(done ? FajrTheme.textSecondary : FajrTheme.textPrimary)
                    Text(done ? "Completed today" : "Tap to mark read")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
            .fajrGroup()
        }
        .buttonStyle(.plain)
    }

    private func sunnahFastStrip(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "moon")
                .font(.footnote)
                .foregroundStyle(FajrTheme.sage)
            Text(text)
                .font(.footnote)
                .foregroundStyle(FajrTheme.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .fajrGroup()
    }

    private func sunnahFastCue(for now: Date) -> String? {
        if let todayFast = IslamicCalendarHelper.sunnahFastReason(
            for: now,
            dayOffset: appState.preferences.hijriDayOffset
        ) {
            return "Today · \(todayFast)"
        }
        if let tomorrowFast = IslamicCalendarHelper.tomorrowSunnahFastReason(
            from: now,
            dayOffset: appState.preferences.hijriDayOffset
        ) {
            return "Tomorrow · \(tomorrowFast)"
        }
        return nil
    }

    // MARK: - Daily Prayer Ledger (Single Grouped Surface)

    private func prayerLedger(nextEntry: PrayerEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FajrSectionTitle("Prayers", trailing: "Tap to mark prayed")

            VStack(spacing: 0) {
                ForEach(Array(appState.todaySchedule.entries.enumerated()), id: \.element.id) { index, entry in
                    let isDone = todayLog?.isCompleted(entry.prayer) ?? false
                    let isNext = entry.prayer == nextEntry.prayer && entry.time == nextEntry.time

                    Button {
                        togglePrayer(entry.prayer)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                .font(.title3.weight(.light))
                                .foregroundStyle(
                                    isDone ? FajrTheme.sage : (isNext ? FajrTheme.accent : FajrTheme.textTertiary)
                                )
                                .frame(width: 24)

                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(entry.prayer.displayName)
                                    .font(.body.weight(isNext ? .semibold : .regular))
                                    .foregroundStyle(isDone ? FajrTheme.textSecondary : FajrTheme.textPrimary)

                                Text(entry.prayer.arabicName)
                                    .font(.subheadline)
                                    .foregroundStyle(FajrTheme.textTertiary)
                            }

                            Spacer()

                            Text(FajrDateFormatting.timeString(entry.time))
                                .font(FajrType.timeValue)
                                .foregroundStyle(
                                    isDone ? FajrTheme.sage : (isNext ? FajrTheme.accent : FajrTheme.textPrimary)
                                )
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < appState.todaySchedule.entries.count - 1 {
                        FajrHairline(leadingInset: 54)
                    }
                }
            }
            .fajrGroup()
        }
    }

    // MARK: - Quick Controls (2-Column Glance Bar + Slim Live Activity Row)

    private var quickControlsGroup: some View {
        let shield = appState.focusShieldService
        let alarmTime = FajrDateFormatting.timeString(appState.alarmService.nextArmedFajrTime ?? appState.tomorrowSchedule.fajr)
        let shieldNeedsSetup = !shield.isAuthorized || shield.selectionSummary.isEmpty
        let shieldStatus: String = {
            if shield.isShieldEngaged {
                return "Active"
            }
            if shield.activeScheduleCount > 0 {
                return "\(shield.activeScheduleCount) \(shield.activeScheduleCount == 1 ? "window" : "windows")"
            }
            if shieldNeedsSetup {
                return appState.subscriptionService.isPro ? "Set up" : "Set up (1 free)"
            }
            return "Ready"
        }()

        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    HapticEngine.light()
                    appState.selectedTab = .alarm
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: appState.preferences.fajrAlarmEnabled ? "alarm.fill" : "alarm")
                                .font(.body)
                                .foregroundStyle(appState.preferences.fajrAlarmEnabled ? FajrTheme.accent : FajrTheme.textSecondary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FajrTheme.textTertiary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fajr Alarm")
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                            Text(appState.preferences.fajrAlarmEnabled ? alarmTime : "Off")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(FajrTheme.textPrimary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .fajrGroup()
                }
                .buttonStyle(.plain)

                Button {
                    HapticEngine.light()
                    appState.showFocusShieldSheet = true
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: shield.isShieldEngaged ? "shield.fill" : "shield")
                                .font(.body)
                                .foregroundStyle(shield.isShieldEngaged ? FajrTheme.accent : FajrTheme.shieldSlate)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FajrTheme.textTertiary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Focus Shield")
                                .font(.footnote)
                                .foregroundStyle(FajrTheme.textSecondary)
                            Text(shieldStatus)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(
                                    shield.isShieldEngaged || shieldNeedsSetup
                                        ? FajrTheme.accent
                                        : FajrTheme.textPrimary
                                )
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .fajrGroup()
                }
                .buttonStyle(.plain)
            }

            Button {
                HapticEngine.medium()
                Task {
                    await appState.toggleLiveActivity(fajrStreak: fajrStreak)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: appState.liveActivityService.isActive ? "rectangle.topthird.inset.filled" : "dock.rectangle")
                        .font(.subheadline)
                        .foregroundStyle(appState.liveActivityService.isActive ? FajrTheme.sage : FajrTheme.textSecondary)
                        .frame(width: 20)

                    Text("Lock Screen Countdown")
                        .font(.subheadline)
                        .foregroundStyle(FajrTheme.textPrimary)

                    Spacer()

                    if appState.liveActivityService.isActive {
                        Text("On")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FajrTheme.sage)
                    } else if !appState.subscriptionService.isPro {
                        FajrQuietBadge("Pro")
                    } else {
                        Text("Start")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.accent)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .fajrGroup()
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Dismissible Lock & Home Screen Widget Setup Tip

    private var widgetSetupTipRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.grid.2x2")
                .font(.subheadline)
                .foregroundStyle(FajrTheme.accent)
                .frame(width: 20)

            Button {
                HapticEngine.light()
                showWidgetGuideSheet = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add FajrClub to your Lock Screen")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("See next prayer countdown & streak at a glance")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                HapticEngine.light()
                showWidgetGuideSheet = true
            } label: {
                Text("How")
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

            Button {
                HapticEngine.light()
                withAnimation(.easeOut(duration: 0.2)) {
                    widgetTipDismissed = true
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FajrTheme.textTertiary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss widget tip")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .fajrGroup()
    }

    // MARK: - Sun & Night Markers (Single Calm Strip)

    private var nightTimesStrip: some View {
        HStack(spacing: 0) {
            markerColumn(title: "Dhuha", value: FajrDateFormatting.timeString(appState.todaySchedule.dhuha))
            Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 30)
            markerColumn(title: "Midnight", value: FajrDateFormatting.timeString(appState.todaySchedule.midnight))
            Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 30)
            markerColumn(title: "Last Third", value: FajrDateFormatting.timeString(appState.todaySchedule.lastThirdOfNight))
        }
        .padding(.vertical, 14)
        .fajrGroup()
    }

    private func markerColumn(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)
            Text(value)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(FajrTheme.textPrimary)
        }
        .frame(maxWidth: .infinity)
    }

    private var disclaimerFooter: some View {
        Text("\(appState.todaySchedule.method.displayName) · Confirm local masjid iqamah times.")
            .font(.footnote)
            .foregroundStyle(FajrTheme.textTertiary)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .padding(.top, 2)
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
            appState.notificationService.cancelTodaysFajrLastCall()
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
        if prayer == .fajr && nextValue {
            appState.recordPeakDelightForReview(trigger: .fajrStreakMilestone(updatedStreak))
        }
        Task {
            await appState.refreshLiveActivityIfRunning(fajrStreak: updatedStreak)
        }
    }

    private func toggleSurahKahf() {
        HapticEngine.selection()
        let log: DailyPrayerLog
        if let existing = todayLog {
            log = existing
        } else {
            let created = DailyPrayerLog(dateISO: todayISO, date: .now)
            modelContext.insert(created)
            log = created
        }
        log.surahKahfCompleted.toggle()
        log.updatedAt = .now
        try? modelContext.save()
    }
}

// MARK: - Shareable Personal Fajr Streak Proof Card

private struct FajrStreakShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss

    let displayName: String
    let cityName: String
    let hijriDate: String
    let currentStreak: Int
    let longestStreak: Int
    let recentDays: [RecentFajrDay]

    @State private var hideName = true

    private var cardView: some View {
        let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
        let surface = Color(red: 0.098, green: 0.098, blue: 0.112)
        let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
        let sage = Color(red: 0.345, green: 0.659, blue: 0.510)
        let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
        let secondary = Color(red: 0.647, green: 0.631, blue: 0.604)

        return VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("FajrClub")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(copper)
                Spacer()
                Text(hijriDate)
                    .font(.caption)
                    .foregroundStyle(secondary)
            }

            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: currentStreak > 0 ? "flame.fill" : "sunrise")
                        .font(.title2)
                        .foregroundStyle(copper)
                    Text("\(currentStreak)")
                        .font(.system(size: 56, weight: .light, design: .default).monospacedDigit())
                        .foregroundStyle(ink)
                }

                Text(currentStreak == 1 ? "Day Awake for Fajr" : "Days Awake for Fajr")
                    .font(.system(.title3, design: .serif, weight: .semibold))
                    .foregroundStyle(ink)

                Text(
                    hideName || displayName.isEmpty
                        ? cityName
                        : "\(displayName) · \(cityName)"
                )
                .font(.footnote)
                .foregroundStyle(secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)

            // 7-Day Dawn Proof Row
            HStack(spacing: 0) {
                ForEach(recentDays) { day in
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(day.isCompleted ? sage : surface)
                                .frame(width: 28, height: 28)
                            if day.isToday && !day.isCompleted {
                                Circle()
                                    .stroke(copper, lineWidth: 1.5)
                                    .frame(width: 28, height: 28)
                            }
                            if day.isCompleted {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        Text(day.weekdayInitial)
                            .font(.caption2.weight(day.isToday ? .semibold : .regular))
                            .foregroundStyle(day.isToday ? copper : secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 0.5)

            HStack {
                Text(longestStreak > 0 ? "Personal best · \(longestStreak)d" : "Every dawn is a fresh start.")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(secondary)
                Spacer()
                Text("FajrClub · App Store")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(copper)
            }
        }
        .padding(24)
        .frame(width: 340)
        .background(canvas)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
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
            VStack(spacing: 20) {
                cardView
                    .padding(.top, 8)

                Toggle(isOn: $hideName) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hide My Name")
                            .font(.body)
                        Text("Share anonymously to keep worship private")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
                .tint(FajrTheme.accent)
                .padding(16)
                .fajrGroup()

                ShareLink(
                    item: Image(uiImage: renderedImage),
                    preview: SharePreview("FajrClub Streak", image: Image(uiImage: renderedImage))
                ) {
                    Label("Share Streak Card", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(FajrPrimaryButtonStyle())

                Spacer()
            }
            .padding(20)
            .background(FajrDawnCanvas())
            .navigationTitle("Share Streak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Lock Screen & Home Screen Widget Setup Guide

private struct WidgetSetupGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    let nextPrayerName: String
    let nextPrayerTime: String
    let fajrStreak: Int
    let onDismissForever: () -> Void

    var body: some View {
        let obsidian = Color(red: 0.055, green: 0.055, blue: 0.065)
        let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
        let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
        let muted = Color(red: 0.647, green: 0.631, blue: 0.604)

        NavigationStack {
            ZStack {
                FajrDawnCanvas()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        // Mini live preview of FajrClub Lock Screen & Home Screen widgets
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 4) {
                                    Image(systemName: "sunrise")
                                        .font(.caption2)
                                        .foregroundStyle(copper)
                                    Text("Lock Screen")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(muted)
                                }
                                Text("\(nextPrayerName) · \(nextPrayerTime)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(ink)
                                HStack(spacing: 4) {
                                    Image(systemName: "flame.fill")
                                        .font(.caption2)
                                        .foregroundStyle(copper)
                                    Text("\(fajrStreak)d streak")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(muted)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(obsidian))

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: "sunrise")
                                        .font(.caption2)
                                        .foregroundStyle(copper)
                                    Spacer()
                                    Text("\(fajrStreak)d")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(copper)
                                }
                                Text(nextPrayerName)
                                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                                    .foregroundStyle(ink)
                                Text(nextPrayerTime)
                                    .font(.caption.weight(.medium).monospacedDigit())
                                    .foregroundStyle(copper)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(obsidian))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            FajrSectionTitle("Add to Lock Screen")
                            VStack(alignment: .leading, spacing: 12) {
                                guideStep(number: "1", text: "Touch and hold your iPhone Lock Screen, then tap Customize.")
                                guideStep(number: "2", text: "Tap the widget strip right below the clock.")
                                guideStep(number: "3", text: "Search for FajrClub and pick the circular or countdown widget.")
                            }
                            .padding(16)
                            .fajrGroup()
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            FajrSectionTitle("Add to Home Screen")
                            VStack(alignment: .leading, spacing: 12) {
                                guideStep(number: "1", text: "Touch and hold any empty space on your Home Screen until apps jiggle.")
                                guideStep(number: "2", text: "Tap Edit (+) in the top-left corner and choose Add Widget.")
                                guideStep(number: "3", text: "Search for FajrClub and choose Small or Medium.")
                            }
                            .padding(16)
                            .fajrGroup()
                        }

                        Button("Got It") {
                            onDismissForever()
                            dismiss()
                        }
                        .buttonStyle(FajrPrimaryButtonStyle())
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Widgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func guideStep(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(FajrTheme.accent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(FajrTheme.accent.opacity(0.12)))

            Text(text)
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
