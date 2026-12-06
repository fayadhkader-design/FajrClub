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

    private let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
    private let surface = Color(red: 0.098, green: 0.098, blue: 0.112)
    private let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
    private let sage = Color(red: 0.345, green: 0.659, blue: 0.510)
    private let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
    private let secondaryInk = Color(red: 0.647, green: 0.631, blue: 0.604)

    var body: some View {
        let next = entry.snapshot.nextPrayerEntry(after: entry.date)

        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: next.prayer.sfSymbol)
                        .font(.caption2)
                    Text(next.prayer.displayName)
                        .font(.caption2.weight(.semibold))
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(next.time, style: .time)
                        .font(.caption2.monospacedDigit())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)
            }
            .containerBackground(for: .widget) { Color.clear }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: next.prayer.sfSymbol)
                        .font(.caption)
                    Text("\(next.prayer.displayName) · \(next.time.formatted(date: .omitted, time: .shortened))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .lineLimit(1)
                }
                Text(next.time, style: .timer)
                    .font(.title3.weight(.medium).monospacedDigit())
                HStack(spacing: 4) {
                    Image(systemName: "flame")
                        .font(.caption2)
                    Text("\(entry.snapshot.fajrStreak)d · \(entry.snapshot.schedule.location.cityName)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }

        case .systemMedium:
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Image(systemName: next.prayer.sfSymbol)
                                .font(.footnote)
                                .foregroundStyle(copper)
                            Text(next.prayer.displayName)
                                .font(.system(.headline, design: .serif, weight: .semibold))
                                .foregroundStyle(ink)
                        }
                        Text(next.time, style: .timer)
                            .font(.title2.weight(.light).monospacedDigit())
                            .foregroundStyle(copper)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 4) {
                            Image(systemName: "flame")
                                .font(.caption2)
                                .foregroundStyle(copper)
                            Text("\(entry.snapshot.fajrStreak)d Fajr")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(ink)
                        }
                        Text(entry.snapshot.schedule.location.cityName)
                            .font(.caption2)
                            .foregroundStyle(secondaryInk)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(entry.snapshot.schedule.entries) { prayerEntry in
                        let isNext = prayerEntry.prayer == next.prayer
                        let isDone = entry.snapshot.completedPrayersToday.contains(prayerEntry.prayer)
                        VStack(spacing: 3) {
                            Text(prayerEntry.prayer.displayName)
                                .font(.caption2.weight(isNext ? .semibold : .regular))
                                .foregroundStyle(isNext ? canvas : (isDone ? sage : secondaryInk))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(prayerEntry.time.formatted(date: .omitted, time: .shortened))
                                .font(.caption2.weight(.medium).monospacedDigit())
                                .foregroundStyle(isNext ? canvas : ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .padding(.horizontal, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isNext ? copper : surface)
                        )
                    }
                }
            }
            .padding(14)
            .containerBackground(for: .widget) { canvas }

        default: // .systemSmall
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: next.prayer.sfSymbol)
                        .font(.footnote)
                        .foregroundStyle(copper)
                    Spacer()
                    HStack(spacing: 3) {
                        Image(systemName: "flame")
                            .font(.caption2)
                            .foregroundStyle(copper)
                        Text("\(entry.snapshot.fajrStreak)d")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(secondaryInk)
                    }
                }

                Spacer(minLength: 0)

                Text(next.prayer.displayName)
                    .font(.system(.title3, design: .serif, weight: .semibold))
                    .foregroundStyle(ink)

                Text(next.time.formatted(date: .omitted, time: .shortened))
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(copper)

                Text(next.time, style: .timer)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(secondaryInk)

                Text(entry.snapshot.schedule.location.cityName)
                    .font(.caption2)
                    .foregroundStyle(secondaryInk.opacity(0.8))
                    .lineLimit(1)
            }
            .padding(14)
            .containerBackground(for: .widget) { canvas }
        }
    }
}

struct NextPrayerWidget: Widget {
    let kind: String = "FajrClubNextPrayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextPrayerTimelineProvider()) { entry in
            NextPrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("Next Prayer")
        .description("Countdown to the next prayer and your daily Fajr streak.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
