import ActivityKit
import Foundation
import Observation

/// Manages native iOS ActivityKit Lock Screen & Dynamic Island Live Activities
/// for Next-Prayer countdowns and Ramadan Suhoor / Iftar fasting progress.
@MainActor
@Observable
public final class LiveActivityService {
    public private(set) var isActive: Bool = false
    public private(set) var statusMessage: String?

    public var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public init() {
        syncActiveFlag()
    }

    public func syncActiveFlag() {
        isActive = !Activity<FajrActivityAttributes>.activities.isEmpty
    }

    public func startOrUpdate(
        nextPrayer: PrayerEntry,
        today: PrayerSchedule,
        tomorrow: PrayerSchedule,
        ramadanState: RamadanCountdownState,
        ramadanModeEnabled: Bool,
        fajrStreak: Int,
        fajrAlarmArmed: Bool
    ) async {
        statusMessage = nil
        guard areActivitiesEnabled else {
            statusMessage = "Enable Live Activities in iOS Settings → FajrClub."
            syncActiveFlag()
            return
        }

        let previousPrayerTime = today.entries.last(where: { $0.time < nextPrayer.time })?.time
            ?? today.fajr.addingTimeInterval(-3600 * 6)

        let state = FajrActivityAttributes.ContentState(
            nextPrayerName: nextPrayer.prayer.displayName,
            nextPrayerArabic: nextPrayer.prayer.arabicName,
            nextPrayerSymbol: nextPrayer.prayer.sfSymbol,
            nextPrayerTime: nextPrayer.time,
            windowStartTime: previousPrayerTime,
            fajrStreak: fajrStreak,
            ramadanModeEnabled: ramadanModeEnabled,
            ramadanPhaseLabel: ramadanState.phase.label,
            ramadanWindowStart: ramadanState.windowStart,
            ramadanWindowEnd: ramadanState.windowEnd,
            ramadanDayNumber: ramadanState.ramadanDayNumber,
            fajrAlarmArmed: fajrAlarmArmed
        )

        let content = ActivityContent(
            state: state,
            staleDate: nextPrayer.time.addingTimeInterval(60)
        )

        if let existing = Activity<FajrActivityAttributes>.activities.first {
            await existing.update(content)
            statusMessage = "Live Activity updated for \(nextPrayer.prayer.displayName)"
            syncActiveFlag()
            return
        }

        let attributes = FajrActivityAttributes(
            cityName: today.location.cityName,
            calculationMethodShortName: today.method.shortName
        )

        do {
            _ = try Activity<FajrActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            statusMessage = "Live Activity pinned to Lock Screen & Dynamic Island"
            HapticEngine.success()
        } catch {
            statusMessage = "Could not start Live Activity: \(error.localizedDescription)"
        }
        syncActiveFlag()
    }

    public func endAll() async {
        for activity in Activity<FajrActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        statusMessage = "Live Activity ended"
        syncActiveFlag()
    }
}
