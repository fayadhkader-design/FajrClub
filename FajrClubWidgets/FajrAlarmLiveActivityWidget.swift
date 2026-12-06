import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

/// Native iOS 26 AlarmKit Live Activity presentation for Fajr / Suhoor / Failsafe alarms
/// on the Lock Screen and Dynamic Island.
struct FajrAlarmLiveActivityWidget: Widget {
    private let obsidian = Color(red: 0.035, green: 0.047, blue: 0.071)
    private let gold = Color(red: 0.898, green: 0.663, blue: 0.322)
    private let emerald = Color(red: 0.204, green: 0.827, blue: 0.600)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<FajrAlarmMetadata>.self) { context in
            let metadata = context.attributes.metadata
            let mission = metadata?.mission ?? .morningDhikr

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "alarm.waves.left.and.right.fill")
                        .foregroundStyle(gold)
                    Text(metadata?.label ?? "Fajr Alarm")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    alarmModeLabel(context.state.mode)
                }

                HStack {
                    Text("Mission: \(mission.displayName)")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Button(intent: StartWakeMissionIntent(
                        alarmID: context.state.alarmID.uuidString,
                        mission: mission
                    )) {
                        Label("Start Mission", systemImage: mission.sfSymbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(obsidian)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(gold)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .activityBackgroundTint(obsidian)
            .activitySystemActionForegroundColor(gold)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.metadata?.label ?? "Fajr", systemImage: "alarm.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(gold)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    alarmModeLabel(context.state.mode)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    let mission = context.attributes.metadata?.mission ?? .morningDhikr
                    Button(intent: StartWakeMissionIntent(
                        alarmID: context.state.alarmID.uuidString,
                        mission: mission
                    )) {
                        Label("Open \(mission.displayName)", systemImage: mission.sfSymbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(obsidian)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(emerald)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } compactLeading: {
                Image(systemName: "alarm.waves.left.and.right.fill")
                    .foregroundStyle(gold)
            } compactTrailing: {
                alarmModeLabel(context.state.mode)
            } minimal: {
                Image(systemName: "alarm.fill")
                    .foregroundStyle(gold)
            }
            .keylineTint(gold)
        }
    }

    @ViewBuilder
    private func alarmModeLabel(_ mode: AlarmPresentationState.Mode) -> some View {
        switch mode {
        case .countdown(let countdown):
            Text(countdown.fireDate, style: .timer)
                .font(.system(.caption, design: .monospaced, weight: .bold))
                .foregroundStyle(gold)
        case .alert(let alert):
            Text(String(format: "%02d:%02d", alert.time.hour, alert.time.minute))
                .font(.system(.caption, design: .monospaced, weight: .bold))
                .foregroundStyle(emerald)
        case .paused:
            Text("Paused")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
        @unknown default:
            Text("Fajr")
                .font(.caption2.weight(.bold))
                .foregroundStyle(gold)
        }
    }
}
