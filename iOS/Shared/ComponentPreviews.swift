import EVAKit
import EVAUI
import SwiftUI

#Preview("Zeilen") {
    VStack(spacing: 8) {
        ForEach(PreviewSamples.departures()) { DepartureRowView(departure: $0, fetchedAt: Date()) }
        CountdownPill(minutes: 1)
        ErrorBox("Keine Internetverbindung") {}
    }
    .padding()
}

#Preview("Stop-Karte") {
    let state = DepartureBoard.State(departures: PreviewSamples.departures(), fetchedAt: Date(), loading: false)
    StopCardView(stop: PreviewSamples.stop, state: state, distanceKm: 0.35, expanded: false) {}
        .padding()
}
