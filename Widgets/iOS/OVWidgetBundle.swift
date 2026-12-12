import SwiftUI
import WidgetKit

@main
struct OVWidgetBundle: WidgetBundle {
    var body: some Widget {
        DepartureWidget()
        HomeWidget()
        TripLiveActivity()
    }
}
