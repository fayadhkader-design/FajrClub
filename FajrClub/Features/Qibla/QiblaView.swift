import SwiftData
import SwiftUI

public struct QiblaView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    private enum Mode: String, CaseIterable {
        case compass = "Compass"
        case tracker = "30-Day Log"
    }

    @State private var selectedMode: Mode = .compass
    @State private var editingDayDate: Date?
    @State private var showRecordShareSheet = false

    public init() {}

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            VStack(spacing: 14) {
                Picker("Section", selection: $selectedMode) {
                    ForEach(Mode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 18)
                .padding(.top, 6)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        if selectedMode == .compass {
                            compassSection
                        } else {
                            logSection
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
                    .padding(.bottom, 32)
                }
            }
        }
        .navigationTitle("Qibla")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            appState.locationService.startCompassUpdates()
        }
        .onDisappear {
            appState.locationService.stopCompassUpdates()
        }
        .sheet(isPresented: Binding(
            get: { editingDayDate != nil },
            set: { if !$0 { editingDayDate = nil } }
        )) {
            if let date = editingDayDate {
                dayLogEditorSheet(for: date)
            }
        }
        .sheet(isPresented: $showRecordShareSheet) {
            recordShareSheet
        }
    }

    // MARK: - Architectural Qibla Compass

    private var compassSection: some View {
        let loc = appState.locationService
        let aligned = loc.isAlignedWithQibla
        let bearing = loc.qiblaBearingDegrees
        let distanceKm = Int(loc.distanceToKaabaKm.rounded())
        let distanceMiles = Int(loc.distanceToKaabaMiles.rounded())

        return VStack(spacing: 22) {
            // Alignment cue & city
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(aligned ? FajrTheme.sage : FajrTheme.accent)
                        .frame(width: 7, height: 7)
                    Text(aligned ? "Aligned with Qibla" : turnHintText(delta: loc.relativeAngleToQibla))
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(aligned ? FajrTheme.sage : FajrTheme.textPrimary)
                }
                Spacer()
                Text(loc.activeLocation.cityName)
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
            .padding(.horizontal, 4)

            // Precision Matte Compass Dial (Zero neon glow, bespoke Kaaba vector)
            ZStack {
                Circle()
                    .fill(FajrTheme.surface)
                    .frame(width: 274, height: 274)
                    .overlay(
                        Circle()
                            .stroke(
                                aligned ? FajrTheme.sage : FajrTheme.separator,
                                lineWidth: aligned ? 2 : 1
                            )
                    )

                // Hairline inner reference ring & subtle crosshairs
                Circle()
                    .stroke(FajrTheme.separator, lineWidth: 0.5)
                    .frame(width: 196, height: 196)

                Rectangle()
                    .fill(FajrTheme.separator)
                    .frame(width: 0.5, height: 180)
                Rectangle()
                    .fill(FajrTheme.separator)
                    .frame(width: 180, height: 0.5)

                // Top alignment index notch (device forward axis)
                Capsule()
                    .fill(aligned ? FajrTheme.sage : FajrTheme.textPrimary)
                    .frame(width: 2.5, height: 12)
                    .offset(y: -144)

                // Rotating compass ring
                ZStack {
                    ForEach(0..<36, id: \.self) { tick in
                        let isMajor = tick % 9 == 0
                        Rectangle()
                            .fill(isMajor ? FajrTheme.textSecondary : FajrTheme.textTertiary.opacity(0.45))
                            .frame(width: isMajor ? 1.5 : 0.75, height: isMajor ? 12 : 6)
                            .offset(y: -124)
                            .rotationEffect(.degrees(Double(tick) * 10))
                    }

                    cardinalLabel("N", angle: 0, color: FajrTheme.destructive)
                    cardinalLabel("E", angle: 90, color: FajrTheme.textTertiary)
                    cardinalLabel("S", angle: 180, color: FajrTheme.textTertiary)
                    cardinalLabel("W", angle: 270, color: FajrTheme.textTertiary)

                    // Qibla needle with bespoke Kaaba glyph
                    VStack(spacing: 4) {
                        KaabaGlyph(size: 20, accentColor: aligned ? FajrTheme.sage : FajrTheme.accent)
                        Capsule()
                            .fill(aligned ? FajrTheme.sage : FajrTheme.accent)
                            .frame(width: 2.5, height: 68)
                        Spacer()
                    }
                    .frame(height: 232)
                    .rotationEffect(.degrees(bearing))
                }
                .rotationEffect(.degrees(-loc.headingDegrees))
                .animation(.interpolatingSpring(stiffness: 140, damping: 20), value: loc.headingDegrees)

                // Center bearing readout
                VStack(spacing: 2) {
                    Text(String(format: "%.1f°", bearing))
                        .font(.title2.weight(.light).monospacedDigit())
                        .foregroundStyle(aligned ? FajrTheme.sage : FajrTheme.textPrimary)
                    Text(cardinalDirection(for: bearing))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .frame(width: 96, height: 96)
                .background(Circle().fill(FajrTheme.canvas))
                .overlay(Circle().stroke(FajrTheme.separator, lineWidth: 0.75))
            }
            .padding(.vertical, 8)

            // Single Grouped Telemetry Strip
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    Text("Bearing")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text(String(format: "%.1f° %@", bearing, cardinalDirection(for: bearing)))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(FajrTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(FajrTheme.separator)
                    .frame(width: 0.5, height: 34)

                VStack(spacing: 3) {
                    Text("Distance to Makkah")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                    Text("\(distanceKm.formatted()) km")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("\(distanceMiles.formatted()) mi")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(FajrTheme.textTertiary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 16)
            .fajrGroup()

            if !loc.isHeadingAvailable {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Heading Preview")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                        Text(String(format: "%.0f°", loc.headingDegrees))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(FajrTheme.accent)
                    }
                    Slider(
                        value: Binding(
                            get: { loc.headingDegrees },
                            set: { loc.setSimulatedHeading($0) }
                        ),
                        in: 0...359
                    )
                    .tint(FajrTheme.accent)
                    Text("Live compass updates automatically on an iPhone with haptic alignment feedback.")
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .padding(16)
                .fajrGroup()
            } else {
                Text("Hold your iPhone flat and away from magnets for accurate alignment.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
        }
    }

    private func cardinalLabel(_ text: String, angle: Double, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .offset(y: -102)
            .rotationEffect(.degrees(angle))
    }

    // MARK: - 30-Day Fajr & Fasting Log

    private var logSection: some View {
        let map = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        let currentStreak = StreakCalculator.currentFajrStreak(
            logsByISO: map,
            allowWeeklyFreeze: appState.streakFreezeActive
        )
        let bestStreak = StreakCalculator.longestFajrStreak(logs: logs)
        let todayISO = SharedAlarmStateStore.isoDayString()
        let todayLog = map[todayISO]
        let days = last30Days()
        let fajr30Count = days.reduce(0) { acc, day in
            acc + (map[SharedAlarmStateStore.isoDayString(for: day)]?.fajrCompleted == true ? 1 : 0)
        }
        let totalPrayers30 = days.reduce(0) { acc, day in
            acc + (map[SharedAlarmStateStore.isoDayString(for: day)]?.completedCount ?? 0)
        }
        let fasts30Count = days.reduce(0) { acc, day in
            acc + (map[SharedAlarmStateStore.isoDayString(for: day)]?.fastedToday == true ? 1 : 0)
        }
        let fajrPercent = Int((Double(fajr30Count) / 30.0 * 100.0).rounded())

        return VStack(alignment: .leading, spacing: 20) {
            // Single Calm Summary Strip
            VStack(spacing: 14) {
                HStack(spacing: 0) {
                    summaryColumn(value: "\(currentStreak)d", label: "Fajr Streak", tint: FajrTheme.accent)
                    Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 32)
                    summaryColumn(value: "\(bestStreak)d", label: "Best", tint: FajrTheme.textPrimary)
                    Rectangle().fill(FajrTheme.separator).frame(width: 0.5, height: 32)
                    summaryColumn(value: "\(fajrPercent)%", label: "30-Day Rate", tint: FajrTheme.sage)
                }

                FajrHairline()

                HStack {
                    Text("\(totalPrayers30) of 150 prayers · \(fasts30Count) fasts")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(FajrTheme.textSecondary)
                    Spacer()
                    if appState.streakFreezeActive {
                        Label("Freeze On", systemImage: "snowflake")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FajrTheme.sage)
                    } else if !appState.subscriptionService.isPro {
                        Button("Weekly Freeze") {
                            appState.presentPaywall(headline: "Protect your streak with a weekly freeze.")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FajrTheme.accent)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 16)
            .fajrGroup()

            // Today's Fast + Discreet Excused Mode Group
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fasting Today")
                            .font(.body)
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Log Ramadan or Sunnah fasts")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        toggleFastedToday()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: todayLog?.fastedToday == true ? "checkmark.circle.fill" : "circle")
                                .font(.body)
                            Text(todayLog?.fastedToday == true ? "Logged" : "Log Fast")
                                .font(.subheadline.weight(.medium))
                        }
                        .foregroundStyle(todayLog?.fastedToday == true ? FajrTheme.sage : FajrTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)

                FajrHairline(leadingInset: 16)

                Toggle(isOn: Binding(
                    get: { appState.preferences.excusedModeEnabled },
                    set: { newValue in
                        HapticEngine.selection()
                        appState.preferences.excusedModeEnabled = newValue
                        if newValue {
                            setExcused(date: .now, iso: todayISO, value: true)
                        }
                        appState.syncFocusShield()
                        Task {
                            await appState.syncAlarms()
                            await appState.syncNotifications()
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Excused Mode")
                            .font(.body)
                            .foregroundStyle(FajrTheme.textPrimary)
                        Text("Pause streaks for menstruation, travel, or illness")
                            .font(.footnote)
                            .foregroundStyle(FajrTheme.textSecondary)
                    }
                }
                .tint(FajrTheme.shieldSlate)
                .padding(16)
            }
            .fajrGroup()

            // Real Calendar 30-Day Grid
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Last 30 Days")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FajrTheme.textSecondary)
                    Spacer()
                    Button {
                        HapticEngine.light()
                        showRecordShareSheet = true
                    } label: {
                        Label("Share Card", systemImage: "square.and.arrow.up")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(FajrTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)

                VStack(alignment: .leading, spacing: 14) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(days, id: \.self) { date in
                            let iso = SharedAlarmStateStore.isoDayString(for: date)
                            let log = map[iso]
                            let fajr = log?.fajrCompleted ?? false
                            let fasted = log?.fastedToday ?? false
                            let excused = log?.isExcused ?? false
                            let isToday = iso == todayISO
                            let dayNum = Calendar.current.component(.day, from: date)

                            Button {
                                HapticEngine.selection()
                                editingDayDate = date
                            } label: {
                                VStack(spacing: 4) {
                                    Text("\(dayNum)")
                                        .font(.footnote.weight(isToday || fajr ? .semibold : .regular).monospacedDigit())
                                        .foregroundStyle(
                                            fajr ? FajrTheme.onAccent : (excused ? FajrTheme.shieldSlate : FajrTheme.textPrimary)
                                        )
                                    Circle()
                                        .fill(fasted ? (fajr ? FajrTheme.onAccent : FajrTheme.sage) : Color.clear)
                                        .frame(width: 4, height: 4)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(
                                            fajr
                                                ? FajrTheme.accent
                                                : (excused ? FajrTheme.shieldSlate.opacity(0.18) : FajrTheme.surfaceElevated)
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(
                                            isToday && !fajr
                                                ? FajrTheme.accent
                                                : (excused && !fajr ? FajrTheme.shieldSlate.opacity(0.45) : Color.clear),
                                            lineWidth: 1.25
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(date.formatted(.dateTime.month(.abbreviated).day())), \(fajr ? "Fajr prayed" : (excused ? "Excused" : "Fajr not logged"))\(fasted ? ", fasted" : "")")
                        }
                    }

                    HStack(spacing: 16) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(FajrTheme.accent)
                                .frame(width: 8, height: 8)
                            Text("Fajr")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                        HStack(spacing: 6) {
                            Circle()
                                .fill(FajrTheme.sage)
                                .frame(width: 6, height: 6)
                            Text("Fasted")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                        HStack(spacing: 6) {
                            Circle()
                                .fill(FajrTheme.shieldSlate.opacity(0.65))
                                .frame(width: 8, height: 8)
                            Text("Excused")
                                .font(.caption)
                                .foregroundStyle(FajrTheme.textSecondary)
                        }
                    }
                }
                .padding(16)
                .fajrGroup()
            }
        }
    }

    private func summaryColumn(value: String, label: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(FajrType.metricValue)
                .foregroundStyle(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func dayLogEditorSheet(for date: Date) -> some View {
        let iso = SharedAlarmStateStore.isoDayString(for: date)
        let log = logs.first(where: { $0.dateISO == iso })
        return NavigationStack {
            Form {
                Section("Prayers") {
                    ForEach(Prayer.allCases) { prayer in
                        let done = log?.isCompleted(prayer) ?? false
                        Button {
                            toggleLog(date: date, iso: iso, prayer: prayer)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(done ? FajrTheme.sage : FajrTheme.textTertiary)
                                Text(prayer.displayName)
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Spacer()
                                Text(prayer.arabicName)
                                    .font(.subheadline)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                        }
                        .listRowBackground(FajrTheme.surface)
                    }
                }

                Section("Fasting & Status") {
                    Button {
                        toggleFast(date: date, iso: iso)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: (log?.fastedToday == true) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle((log?.fastedToday == true) ? FajrTheme.sage : FajrTheme.textTertiary)
                            Text("Fasted on this day")
                                .foregroundStyle(FajrTheme.textPrimary)
                            Spacer()
                        }
                    }
                    .listRowBackground(FajrTheme.surface)

                    Button {
                        let next = !(log?.isExcused ?? false)
                        setExcused(date: date, iso: iso, value: next)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: (log?.isExcused == true) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle((log?.isExcused == true) ? FajrTheme.shieldSlate : FajrTheme.textTertiary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Excused day")
                                    .foregroundStyle(FajrTheme.textPrimary)
                                Text("Preserves your Fajr streak without counting missed days")
                                    .font(.caption)
                                    .foregroundStyle(FajrTheme.textSecondary)
                            }
                            Spacer()
                        }
                    }
                    .listRowBackground(FajrTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FajrDawnCanvas())
            .navigationTitle(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { editingDayDate = nil }
                }
            }
        }
    }

    private func toggleLog(date: Date, iso: String, prayer: Prayer) {
        HapticEngine.selection()
        let log = fetchOrCreateLog(date: date, iso: iso)
        log.setCompleted(prayer, !log.isCompleted(prayer))
        try? modelContext.save()
    }

    private func toggleFast(date: Date, iso: String) {
        HapticEngine.selection()
        let log = fetchOrCreateLog(date: date, iso: iso)
        log.fastedToday.toggle()
        log.updatedAt = .now
        try? modelContext.save()
    }

    private func setExcused(date: Date, iso: String, value: Bool) {
        HapticEngine.selection()
        let log = fetchOrCreateLog(date: date, iso: iso)
        log.isExcused = value
        log.updatedAt = .now
        try? modelContext.save()
    }

    private var recordShareSheet: some View {
        let map = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        let days = last30Days()
        let statuses: [DayCellStatus] = days.map { date in
            let log = map[SharedAlarmStateStore.isoDayString(for: date)]
            if log?.fajrCompleted == true { return .fajr }
            if log?.isExcused == true { return .excused }
            return .empty
        }
        let streak = StreakCalculator.currentFajrStreak(
            logsByISO: map,
            allowWeeklyFreeze: appState.streakFreezeActive
        )
        let fajrCount = statuses.filter { $0 == .fajr }.count
        return RecordShareCardSheet(
            displayName: appState.preferences.displayName,
            fajrCount30: fajrCount,
            currentStreak: streak,
            dayStatuses: statuses,
            hijriDate: IslamicCalendarHelper.hijriDateString(for: .now, dayOffset: appState.preferences.hijriDayOffset)
        )
    }

    private func fetchOrCreateLog(date: Date, iso: String) -> DailyPrayerLog {
        if let existing = logs.first(where: { $0.dateISO == iso }) {
            return existing
        }
        let created = DailyPrayerLog(dateISO: iso, date: date)
        modelContext.insert(created)
        return created
    }

    private func toggleFastedToday() {
        HapticEngine.medium()
        let todayISO = SharedAlarmStateStore.isoDayString()
        let log: DailyPrayerLog
        if let existing = logs.first(where: { $0.dateISO == todayISO }) {
            log = existing
        } else {
            let created = DailyPrayerLog(dateISO: todayISO, date: .now)
            modelContext.insert(created)
            log = created
        }
        log.fastedToday.toggle()
        log.updatedAt = .now
        try? modelContext.save()
    }

    private func last30Days() -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return (0..<30).reversed().compactMap { offset in
            cal.date(byAdding: .day, value: -offset, to: today)
        }
    }

    private func turnHintText(delta: Double) -> String {
        if delta > 0 {
            return String(format: "Turn %.0f° right", abs(delta))
        }
        return String(format: "Turn %.0f° left", abs(delta))
    }

    private func cardinalDirection(for degrees: Double) -> String {
        let directions = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
                          "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let idx = Int((degrees + 11.25) / 22.5) % 16
        return directions[idx]
    }
}

private enum DayCellStatus: Hashable {
    case fajr
    case excused
    case empty
}

private struct RecordShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss

    let displayName: String
    let fajrCount30: Int
    let currentStreak: Int
    let dayStatuses: [DayCellStatus]
    let hijriDate: String

    @State private var hideName = true

    private var cardView: some View {
        let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
        let surface = Color(red: 0.098, green: 0.098, blue: 0.112)
        let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
        let slate = Color(red: 0.537, green: 0.651, blue: 0.780)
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
                Text(hideName || displayName.isEmpty ? "30-Day Fajr Record" : "\(displayName)'s Fajr Record")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(ink)
                Text("\(fajrCount30) of 30 mornings · \(currentStreak)d streak")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(secondary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(Array(dayStatuses.enumerated()), id: \.offset) { _, status in
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            status == .fajr
                                ? copper
                                : (status == .excused ? slate.opacity(0.35) : surface)
                        )
                        .frame(height: 30)
                }
            }

            HStack {
                Text("May Allah accept every morning.")
                    .font(.caption)
                    .foregroundStyle(secondary)
                Spacer()
                Text("fajrclub.app")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(copper)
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
                    preview: SharePreview("30-Day Fajr Record", image: Image(uiImage: renderedImage))
                ) {
                    Label("Share Image Card", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(FajrPrimaryButtonStyle())

                Spacer()
            }
            .padding(20)
            .background(FajrDawnCanvas())
            .navigationTitle("Share Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
