import EVAKit
import MapKit
import SwiftUI

/// Karte mit den konfigurierten Haltestellen und dem eigenen Standort.
struct StopsMapView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss

    private var located: [(stop: Stop, coordinate: CLLocationCoordinate2D)] {
        settings.stops.compactMap { s in
            guard let la = s.lat, let lo = s.lon else { return nil }
            return (s, CLLocationCoordinate2D(latitude: la, longitude: lo))
        }
    }

    var body: some View {
        NavigationStack {
            Map {
                UserAnnotation()
                ForEach(located, id: \.stop.id) { item in
                    Marker(item.stop.stopName, systemImage: "tram.fill", coordinate: item.coordinate)
                }
            }
            .mapControls { MapUserLocationButton(); MapCompass() }
            .navigationTitle("Karte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}
