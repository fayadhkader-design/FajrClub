import SwiftUI
import WidgetKit

struct NextPrayerTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedScheduleSnapshot
}

struct NextPrayerTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextPrayerTimelineEntry {
        NextPrayerTimelineEntry(date: .now, snapshot: .fallback(now: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (NextPrayerTimelineEntry) -> Void) {
        let now = Date.now
        let base = SharedScheduleSnapshotStore.load() ?? .fallback(now: now)
        completion(NextPrayerTimelineEntry(date: now, snapshot: base.refreshed(for: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextPrayerTimelineEntry>) -> Void) {
        let now = Date.now
        let base = SharedScheduleSnapshotStore.load() ?? .fallback(now: now)
        let snapshot = base.refreshed(for: now)
        var entries: [NextPrayerTimelineEntry] = [
            NextPrayerTimelineEntry(date: now, snapshot: snapshot)
        ]

        for prayerEntry in snapshot.schedule.entries where prayerEntry.time > now {
            entries.append(NextPrayerTimelineEntry(date: prayerEntry.time.addingTimeInterval(5), snapshot: snapshot))
        }

        // Schedule a fresh rollover entry just after local midnight so widgets never go stale
        if let nextMidnight = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0, second: 10),
            matchingPolicy: .nextTime
        ) {
            let tomorrowSnapshot = base.refreshed(for: nextMidnight)
            entries.append(NextPrayerTimelineEntry(date: nextMidnight, snapshot: tomorrowSnapshot))
        }

        entries.sort { $0.date < $1.date }
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 45, to: now) ?? now.addingTimeInterval(2700)
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}

struct NextPrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextPrayerTimelineEntry

    private var obsidian: Color { Color(red: 0.035, green: 0.047, blue: 0.071) }
    private var gold: Color { Color(red: 0.898, green: 0.663, blue: 0.322) }
    private var emerald: Color { Color(red: 0.204, green: 0.827, blue: 0.600) }

    var body: some View {
        let next = entry.snapshot.nextPrayerEntry(after: entry.date)

        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: next.prayer.sfSymbol)
                        .font(.caption2)
                    Text(next.prayer.displayName.prefix(4))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                    Text(next.time, style: .time)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .minimumScaleFactor(0.7)
                }
            }
            .containerBackground(for: .widget) { Color.clear }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: next.prayer.sfSymbol)
                    Text("\(next.prayer.displayName) • \(next.time.formatted(date: .omitted, time: .shortened))")
                        .font(.caption.weight(.bold))
                }
                Text(next.time, style: .timer)
                    .font(.system(.title3, design: .monospaced, weight: .bold))
                Text("🔥 \(entry.snapshot.fajrStreak)d Fajr • \(entry.snapshot.schedule.location.cityName)")
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }

        case .systemMedium:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: next.prayer.sfSymbol)
                                .foregroundStyle(gold)
                            Text("NEXT: \(next.prayer.displayName.uppercased())")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(gold)
                        }
                        Text(next.time, style: .timer)
                            .font(.system(size: 24, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Label("\(entry.snapshot.fajrStreak)d Fajr", systemImage: "flame.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(gold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(gold.opacity(0.16))
                            .clipShape(Capsule())
                        Text(entry.snapshot.schedule.location.cityName)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }

                HStack(spacing: 6) {
                    ForEach(entry.snapshot.schedule.entries) { prayerEntry in
                        let isNext = prayerEntry.prayer == next.prayer
                        let isDone = entry.snapshot.completedPrayersToday.contains(prayerEntry.prayer)
                        VStack(spacing: 3) {
                            Text(prayerEntry.prayer.displayName.prefix(3))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(isNext ? obsidian : (isDone ? emerald : .white.opacity(0.65)))
                            Text(prayerEntry.time.formatted(date: .omitted, time: .shortened))
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(isNext ? obsidian : .white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isNext ? gold : Color.white.opacity(0.07))
                        )
                    }
                }
            }
            .padding(14)
            .containerBackground(for: .widget) {
                LinearGradient(
                    colors: [Color(red: 0.08, green: 0.10, blue: 0.15), obsidian],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

        default: // .systemSmall
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: next.prayer.sfSymbol)
                        .foregroundStyle(gold)
                    Spacer()
                    Label("\(entry.snapshot.fajrStreak)d", systemImage: "flame.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(gold)
                }

                Spacer(minLength: 0)

                Text(next.prayer.displayName)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text(next.time.formatted(date: .omitted, time: .shortened))
                    .font(.system(.subheadline, design: .monospaced, weight: .bold))
                    .foregroundStyle(gold)

                Text(next.time, style: .timer)
                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                    .foregroundStyle(emerald)

                Text(entry.snapshot.schedule.location.cityName)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .padding(14)
            .containerBackground(for: .widget) {
                LinearGradient(
                    colors: [Color(red: 0.09, green: 0.11, blue: 0.17), obsidian],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}

struct NextPrayerWidget: Widget {
    let kind: String = "FajrClubNextPrayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextPrayerTimelineProvider()) { entry in
            NextPrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("Next Prayer & Fajr Streak")
        .description("Live 100% on-device countdown to the next Salah and your daily Fajr streak.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
