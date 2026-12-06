import SwiftData
import SwiftUI

public struct QiblaView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DailyPrayerLog.dateISO, order: .reverse) private var logs: [DailyPrayerLog]

    private enum Mode: String, CaseIterable {
        case compass = "Qibla Compass"
        case tracker = "30-Day Tracker"
    }

    @State private var selectedMode: Mode = .compass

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
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        if selectedMode == .compass {
                            compassSection
                        } else {
                            ramadanTrackerSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationTitle("Qibla & Tracker")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            appState.locationService.startCompassUpdates()
        }
        .onDisappear {
            appState.locationService.stopCompassUpdates()
        }
    }

    // MARK: - Qibla Compass

    private var compassSection: some View {
        let loc = appState.locationService
        let aligned = loc.isAlignedWithQibla
        let bearing = loc.qiblaBearingDegrees
        let distanceKm = Int(loc.distanceToKaabaKm.rounded())
        let distanceMiles = Int(loc.distanceToKaabaMiles.rounded())

        return VStack(spacing: 16) {
            HStack {
                FajrStatusPill(
                    aligned ? "Aligned with Kaaba" : turnHintText(delta: loc.relativeAngleToQibla),
                    systemImage: aligned ? "checkmark.seal.fill" : "safari.fill",
                    tint: aligned ? FajrTheme.emerald : FajrTheme.horizonGold
                )
                Spacer()
                Text(loc.activeLocation.cityName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.textSecondary)
            }

            // Precision Dial
            ZStack {
                Circle()
                    .fill(FajrTheme.surfaceElevated)
                    .frame(width: 280, height: 280)
                    .overlay(
                        Circle()
                            .stroke(
                                aligned ? FajrTheme.emerald : FajrTheme.horizonGold.opacity(0.35),
                                lineWidth: aligned ? 3.5 : 1.5
                            )
                    )
                    .shadow(color: (aligned ? FajrTheme.emerald : FajrTheme.horizonGold).opacity(0.22), radius: 22)

                // Cardinal Compass Ring rotated opposite to device heading
                ZStack {
                    ForEach(0..<36, id: \.self) { tick in
                        let isMajor = tick % 9 == 0
                        Rectangle()
                            .fill(isMajor ? FajrTheme.textPrimary.opacity(0.75) : FajrTheme.textMuted.opacity(0.45))
                            .frame(width: isMajor ? 2.5 : 1, height: isMajor ? 14 : 7)
                            .offset(y: -124)
                            .rotationEffect(.degrees(Double(tick) * 10))
                    }

                    cardinalLabel("N", angle: 0, color: FajrTheme.coralWarning)
                    cardinalLabel("E", angle: 90, color: FajrTheme.textSecondary)
                    cardinalLabel("S", angle: 180, color: FajrTheme.textSecondary)
                    cardinalLabel("W", angle: 270, color: FajrTheme.textSecondary)

                    // Kaaba Pointer fixed at true Qibla bearing on the compass rose
                    VStack(spacing: 2) {
                        Image(systemName: "building.columns.fill")
                            .font(.title3)
                            .foregroundStyle(aligned ? FajrTheme.emerald : FajrTheme.horizonGold)
                        TrianglePointer()
                            .fill(aligned ? FajrTheme.emerald : FajrTheme.horizonGold)
                            .frame(width: 14, height: 74)
                        Spacer()
                    }
                    .frame(height: 236)
                    .rotationEffect(.degrees(bearing))
                }
                .rotationEffect(.degrees(-loc.headingDegrees))
                .animation(.interpolatingSpring(stiffness: 140, damping: 20), value: loc.headingDegrees)

                // Center hub readout
                VStack(spacing: 3) {
                    Text(String(format: "%.1f°", bearing))
                        .font(.system(size: 26, weight: .bold, design: .monospaced))
                        .foregroundStyle(aligned ? FajrTheme.emerald : FajrTheme.textPrimary)
                    Text(cardinalDirection(for: bearing))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FajrTheme.horizonGold)
                }
                .frame(width: 102, height: 102)
                .background(Circle().fill(FajrTheme.obsidian))
                .overlay(Circle().stroke(FajrTheme.borderStrong, lineWidth: 1))
            }
            .padding(.vertical, 10)

            // Metrics Row
            HStack(spacing: 10) {
                metricTile(title: "KAABA BEARING", value: String(format: "%.1f° %@", bearing, cardinalDirection(for: bearing)), icon: "safari.fill")
                metricTile(title: "DISTANCE", value: "\(distanceKm.formatted()) km", subtitle: "\(distanceMiles.formatted()) mi", icon: "globe.europe.africa.fill")
            }

            // Simulator / Manual Heading Helper when magnetometer is unavailable
            if !loc.isHeadingAvailable {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Simulator Heading Preview", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FajrTheme.horizonGold)
                        Spacer()
                        Text(String(format: "%.0f°", loc.headingDegrees))
                            .font(.system(.caption, design: .monospaced, weight: .bold))
                            .foregroundStyle(FajrTheme.textPrimary)
                    }
                    Slider(
                        value: Binding(
                            get: { loc.headingDegrees },
                            set: { loc.setSimulatedHeading($0) }
                        ),
                        in: 0...359
                    )
                    .tint(FajrTheme.horizonGold)
                    Text("On physical iPhone, live CoreLocation magnetometer updates automatically with haptic alignment lock at ±3°.")
                        .font(.caption2)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                .padding(14)
                .fajrCard()
            } else {
                Text("Hold iPhone flat away from magnets for true-north Kaaba alignment (21.4225° N, 39.8262° E). Coordinates never leave your device.")
                    .font(.caption2)
                    .foregroundStyle(FajrTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
        }
    }

    private func cardinalLabel(_ text: String, angle: Double, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.heavy))
            .foregroundStyle(color)
            .offset(y: -102)
            .rotationEffect(.degrees(angle))
    }

    private func metricTile(title: String, value: String, subtitle: String? = nil, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(FajrTheme.textMuted)
            Text(value)
                .font(.system(.headline, design: .monospaced, weight: .bold))
                .foregroundStyle(FajrTheme.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(FajrTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .fajrCard()
    }

    // MARK: - 30-Day Ramadan & Fajr Tracker

    private var ramadanTrackerSection: some View {
        let map = Dictionary(uniqueKeysWithValues: logs.map { ($0.dateISO, $0) })
        let currentStreak = StreakCalculator.currentFajrStreak(logsByISO: map)
        let bestStreak = StreakCalculator.longestFajrStreak(logs: logs)
        let todayISO = SharedAlarmStateStore.isoDayString()
        let todayLog = map[todayISO]
        let days = last30Days()

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                metricTile(title: "CURRENT FAJR STREAK", value: "\(currentStreak) days", icon: "flame.fill")
                metricTile(title: "BEST STREAK", value: "\(bestStreak) days", icon: "trophy.fill")
            }

            // 1-Tap Fasting Log for Today
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ramadan / Sunnah Fast Today")
                        .font(.headline)
                        .foregroundStyle(FajrTheme.textPrimary)
                    Text("Stored strictly on-device via SwiftData")
                        .font(.caption)
                        .foregroundStyle(FajrTheme.textSecondary)
                }
                Spacer()
                Button {
                    toggleFastedToday()
                } label: {
                    Label(
                        todayLog?.fastedToday == true ? "Fasted" : "Log Fast",
                        systemImage: todayLog?.fastedToday == true ? "checkmark.circle.fill" : "moon.fill"
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(todayLog?.fastedToday == true ? FajrTheme.obsidian : FajrTheme.emerald)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(todayLog?.fastedToday == true ? FajrTheme.emerald : FajrTheme.emerald.opacity(0.16))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .fajrCard(elevated: true)

            VStack(alignment: .leading, spacing: 12) {
                Text("ROLLING 30-DAY FAJR & FASTING HEATMAP")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FajrTheme.textMuted)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, date in
                        let iso = SharedAlarmStateStore.isoDayString(for: date)
                        let log = map[iso]
                        let fajr = log?.fajrCompleted ?? false
                        let fasted = log?.fastedToday ?? false

                        VStack(spacing: 4) {
                            Text("\(index + 1)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(fajr ? FajrTheme.obsidian : FajrTheme.textSecondary)
                            if fasted {
                                Image(systemName: "moon.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(fajr ? FajrTheme.obsidian : FajrTheme.emerald)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(fajr ? FajrTheme.horizonGold : FajrTheme.surfaceElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(fasted ? FajrTheme.emerald : FajrTheme.border, lineWidth: fasted ? 1.5 : 1)
                        )
                    }
                }

                HStack(spacing: 16) {
                    Label("Gold = Fajr Logged", systemImage: "square.fill")
                        .font(.caption2)
                        .foregroundStyle(FajrTheme.horizonGold)
                    Label("Emerald Ring = Fasted", systemImage: "moon.fill")
                        .font(.caption2)
                        .foregroundStyle(FajrTheme.emerald)
                }
            }
            .padding(16)
            .fajrCard()
        }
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

private struct TrianglePointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
