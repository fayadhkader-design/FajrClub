import ActivityKit
import SwiftUI
import WidgetKit

struct FajrLiveActivityWidget: Widget {
    private let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
    private let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
    private let sage = Color(red: 0.345, green: 0.659, blue: 0.510)
    private let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
    private let secondaryInk = Color(red: 0.647, green: 0.631, blue: 0.604)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FajrActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    HStack(spacing: 6) {
                        Image(systemName: context.state.nextPrayerSymbol)
                            .font(.subheadline)
                            .foregroundStyle(copper)
                        Text(context.state.nextPrayerName)
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .foregroundStyle(ink)
                        Text(context.state.nextPrayerArabic)
                            .font(.subheadline)
                            .foregroundStyle(secondaryInk)
                    }
                    Spacer()
                    Text(context.state.nextPrayerTime, style: .timer)
                        .font(.title3.weight(.light).monospacedDigit())
                        .foregroundStyle(copper)
                        .multilineTextAlignment(.trailing)
                }

                if context.state.ramadanModeEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(context.state.ramadanPhaseLabel)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(sage)
                            Spacer()
                            if let day = context.state.ramadanDayNumber {
                                Text("Ramadan Day \(day)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(secondaryInk)
                            }
                        }
                        let safeStart = context.state.ramadanWindowStart
                        let safeEnd = max(safeStart.addingTimeInterval(60), context.state.ramadanWindowEnd)
                        ProgressView(
                            timerInterval: safeStart...safeEnd,
                            countsDown: false
                        )
                        .tint(sage)
                        .labelsHidden()
                    }
                }

                HStack {
                    Text("\(context.attributes.cityName) · \(context.attributes.calculationMethodShortName)")
                        .font(.caption2)
                        .foregroundStyle(secondaryInk)
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "flame")
                            .font(.caption2)
                            .foregroundStyle(copper)
                        Text("\(context.state.fajrStreak)d Fajr")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(ink)
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(canvas)
            .activitySystemActionForegroundColor(copper)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Image(systemName: context.state.nextPrayerSymbol)
                            .font(.subheadline)
                            .foregroundStyle(copper)
                        Text(context.state.nextPrayerName)
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .foregroundStyle(ink)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.nextPrayerTime, style: .timer)
                        .font(.headline.weight(.medium).monospacedDigit())
                        .foregroundStyle(copper)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if context.state.ramadanModeEnabled {
                            HStack {
                                Text(context.state.ramadanPhaseLabel)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(sage)
                                Spacer()
                                Text(context.state.ramadanWindowEnd.formatted(date: .omitted, time: .shortened))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(secondaryInk)
                            }
                            let safeStart = context.state.ramadanWindowStart
                            let safeEnd = max(safeStart.addingTimeInterval(60), context.state.ramadanWindowEnd)
                            ProgressView(
                                timerInterval: safeStart...safeEnd,
                                countsDown: false
                            )
                            .tint(sage)
                            .labelsHidden()
                        }
                        HStack {
                            Text(context.attributes.cityName)
                                .font(.caption2)
                                .foregroundStyle(secondaryInk)
                            Spacer()
                            HStack(spacing: 4) {
                                Image(systemName: "flame")
                                    .font(.caption2)
                                    .foregroundStyle(copper)
                                Text("\(context.state.fajrStreak)d")
                                    .font(.caption2.weight(.medium).monospacedDigit())
                                    .foregroundStyle(ink)
                            }
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.nextPrayerSymbol)
                    .foregroundStyle(copper)
            } compactTrailing: {
                Text(context.state.nextPrayerTime, style: .timer)
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .foregroundStyle(copper)
                    .frame(maxWidth: 58)
            } minimal: {
                Image(systemName: "sunrise")
                    .foregroundStyle(copper)
            }
            .widgetURL(AppConstants.DeepLink.todayTabURL)
            .keylineTint(copper)
        }
    }
}
