import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

/// Native iOS 26 AlarmKit Live Activity presentation for Fajr, Suhoor, and test alarms
/// on the Lock Screen and Dynamic Island.
struct FajrAlarmLiveActivityWidget: Widget {
    private let canvas = Color(red: 0.043, green: 0.043, blue: 0.051)
    private let copper = Color(red: 0.875, green: 0.627, blue: 0.369)
    private let sage = Color(red: 0.345, green: 0.659, blue: 0.510)
    private let ink = Color(red: 0.961, green: 0.949, blue: 0.922)
    private let secondaryInk = Color(red: 0.647, green: 0.631, blue: 0.604)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<FajrAlarmMetadata>.self) { context in
            let metadata = context.attributes.metadata
            let mission = metadata?.mission ?? .morningDhikr
            let usesMission = (metadata?.kind.usesWakeMission ?? false) && (mission != .none)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "alarm")
                        .foregroundStyle(copper)
                    Text(metadata?.label ?? "Prayer Alarm")
                        .font(.system(.headline, design: .serif, weight: .semibold))
                        .foregroundStyle(ink)
                    Spacer()
                    alarmModeLabel(context.state.mode)
                }

                if usesMission {
                    HStack {
                        Text(mission.displayName)
                            .font(.caption)
                            .foregroundStyle(secondaryInk)
                        Spacer()
                        Button(intent: StartWakeMissionIntent(
                            alarmID: context.state.alarmID.uuidString,
                            mission: mission
                        )) {
                            Text("Open Mission")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(canvas)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(copper)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(canvas)
            .activitySystemActionForegroundColor(copper)
        } dynamicIsland: { context in
            let metadata = context.attributes.metadata
            let usesMission = (metadata?.kind.usesWakeMission ?? false) && (metadata?.mission != .none)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(metadata?.label ?? "Prayer", systemImage: "alarm")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(copper)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    alarmModeLabel(context.state.mode)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if usesMission {
                        let mission = metadata?.mission ?? .morningDhikr
                        Button(intent: StartWakeMissionIntent(
                            alarmID: context.state.alarmID.uuidString,
                            mission: mission
                        )) {
                            Text("Open \(mission.displayName)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(canvas)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(copper)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } compactLeading: {
                Image(systemName: "alarm")
                    .foregroundStyle(copper)
            } compactTrailing: {
                alarmModeLabel(context.state.mode)
            } minimal: {
                Image(systemName: "alarm")
                    .foregroundStyle(copper)
            }
            .keylineTint(copper)
        }
    }

    @ViewBuilder
    private func alarmModeLabel(_ mode: AlarmPresentationState.Mode) -> some View {
        switch mode {
        case .countdown(let countdown):
            Text(countdown.fireDate, style: .timer)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(copper)
        case .alert(let alert):
            Text(String(format: "%02d:%02d", alert.time.hour, alert.time.minute))
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(sage)
        case .paused:
            Text("Paused")
                .font(.caption2.weight(.medium))
                .foregroundStyle(secondaryInk)
        @unknown default:
            Text("Alarm")
                .font(.caption2.weight(.medium))
                .foregroundStyle(copper)
        }
    }
}
