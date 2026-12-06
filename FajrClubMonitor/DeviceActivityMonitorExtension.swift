import DeviceActivity
import Foundation
import ManagedSettings

/// Background DeviceActivityMonitor extension that engages and lifts ManagedSettingsStore
/// shields at the user's scheduled Pre-Fajr Bedtime and daily Salah Focus Windows.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        FocusShieldStateStore.applyShield(reason: activity.shieldReason)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        FocusShieldStateStore.clearShield()
    }
}
