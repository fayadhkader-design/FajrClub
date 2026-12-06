import SwiftUI
import WidgetKit

@main
struct FajrClubWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
        FajrLiveActivityWidget()
        FajrAlarmLiveActivityWidget()
    }
}
