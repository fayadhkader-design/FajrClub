import ActivityKit
import SwiftUI
import WidgetKit

struct FajrLiveActivityWidget: Widget {
    private let obsidian = Color(red: 0.035, green: 0.047, blue: 0.071)
    private let gold = Color(red: 0.898, green: 0.663, blue: 0.322)
    private let emerald = Color(red: 0.204, green: 0.827, blue: 0.600)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FajrActivityAttributes.self) { context in
            // Lock Screen / StandBy Banner
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: context.state.nextPrayerSymbol)
                            .foregroundStyle(gold)
                        Text(context.state.nextPrayerName)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                        Text(context.state.nextPrayerArabic)
                            .font(.subheadline)
                            .foregroundStyle(gold.opacity(0.85))
                    }
                    Spacer()
                    Text(context.state.nextPrayerTime, style: .timer)
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                        .foregroundStyle(gold)
                        .multilineTextAlignment(.trailing)
                }

                if context.state.ramadanModeEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(context.state.ramadanPhaseLabel)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(emerald)
                            Spacer()
                            if let day = context.state.ramadanDayNumber {
                                Text("Ramadan Day \(day)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        let safeStart = context.state.ramadanWindowStart
                        let safeEnd = max(safeStart.addingTimeInterval(60), context.state.ramadanWindowEnd)
                        ProgressView(
                            timerInterval: safeStart...safeEnd,
                            countsDown: false
                        )
                        .tint(emerald)
                        .labelsHidden()
                    }
                }

                HStack {
                    Text("\(context.attributes.cityName) • \(context.attributes.calculationMethodShortName)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Label("\(context.state.fajrStreak)d Fajr", systemImage: "flame.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(gold)
                }
            }
            .padding(16)
            .activityBackgroundTint(obsidian)
            .activitySystemActionForegroundColor(gold)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Image(systemName: context.state.nextPrayerSymbol)
                            .foregroundStyle(gold)
                        Text(context.state.nextPrayerName)
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.nextPrayerTime, style: .timer)
                        .font(.system(.headline, design: .monospaced, weight: .bold))
                        .foregroundStyle(gold)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if context.state.ramadanModeEnabled {
                            HStack {
                                Text(context.state.ramadanPhaseLabel)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(emerald)
                                Spacer()
                                Text(context.state.ramadanWindowEnd.formatted(date: .omitted, time: .shortened))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            let safeStart = context.state.ramadanWindowStart
                            let safeEnd = max(safeStart.addingTimeInterval(60), context.state.ramadanWindowEnd)
                            ProgressView(
                                timerInterval: safeStart...safeEnd,
                                countsDown: false
                            )
                            .tint(emerald)
                            .labelsHidden()
                        }
                        HStack {
                            Text(context.attributes.cityName)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                            Spacer()
                            Label("\(context.state.fajrStreak)d streak", systemImage: "flame.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(gold)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.nextPrayerSymbol)
                    .foregroundStyle(gold)
            } compactTrailing: {
                Text(context.state.nextPrayerTime, style: .timer)
                    .font(.system(.caption2, design: .monospaced, weight: .bold))
                    .foregroundStyle(gold)
                    .frame(maxWidth: 58)
            } minimal: {
                Image(systemName: "moon.stars.fill")
                    .foregroundStyle(gold)
            }
            .widgetURL(AppConstants.DeepLink.alarmTabURL)
            .keylineTint(gold)
        }
    }
}
