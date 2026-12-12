import EVAKit
import EVAUI
import MapKit
import SwiftUI

/// Karte mit den konfigurierten Haltestellen, ihren nächsten Abfahrten und dem eigenen Standort.
struct StopsMapView: View {
    /// Dieselben Daten wie auf der Startseite, kein zusätzlicher Abruf.
    let board: DepartureBoard

    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    /// Abfahrts-Karten erst, wenn der sichtbare Ausschnitt höchstens ~2 km hoch ist.
    @State private var zoomedIn = false
    /// Haltestellen, bei denen der Nutzer die Zoom-Voreinstellung per Tipp umgekehrt hat.
    @State private var flipped: Set<String> = []
    private let zoomThresholdDegrees = 0.018

    private func toggle(_ stop: Stop) {
        if flipped.remove(stop.id) == nil { flipped.insert(stop.id) }
    }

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
                    Annotation(item.stop.stopName, coordinate: item.coordinate, anchor: zoomedIn != flipped.contains(item.stop.id) ? .bottom : .center) {
                        if zoomedIn != flipped.contains(item.stop.id) {
                            StopMapLabel(stop: item.stop, coordinate: item.coordinate, state: board.state(for: item.stop),
                                         onToggle: { toggle(item.stop) })
                        } else {
                            Button { toggle(item.stop) } label: {
                                Image(systemName: "tram.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                    .frame(width: 32, height: 32).background(PWA.blue, in: Circle())
                                    .contentShape(Circle().inset(by: -6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("\(item.stop.stopName), Abfahrten einblenden"))
                        }
                    }
                }
            }
            .onMapCameraChange(frequency: .continuous) { ctx in
                let near = ctx.region.span.latitudeDelta <= zoomThresholdDegrees
                if near != zoomedIn { zoomedIn = near; flipped = [] } // Zoom-Wechsel setzt die Umschaltung zurück
            }
            .mapControls { MapUserLocationButton(); MapCompass() }
            .navigationTitle("Karte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

/// Kleine Karte über dem Pin: Haltestellenname und bis zu drei nächste Linien mit Minuten.
private struct StopMapLabel: View {
    let stop: Stop
    let coordinate: CLLocationCoordinate2D
    let state: DepartureBoard.State
    let onToggle: () -> Void

    /// Öffnet Karten mit der Fusswegroute vom aktuellen Standort zur Haltestelle.
    private func openWalkingRoute() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = stop.stopName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { ctx in
            let groups = Array(DepartureGrouping.group(state.departures).prefix(3))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Button(action: onToggle) {
                        Label(stop.stopName, systemImage: "tram.fill")
                            .font(.system(size: 13, weight: .bold)).foregroundStyle(PWA.label).lineLimit(1)
                            .frame(minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("Blendet die Abfahrten aus"))
                    Spacer(minLength: 0)
                    Button(action: openWalkingRoute) {
                        Image(systemName: "figure.walk").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(PWA.blue, in: Circle())
                            .contentShape(Circle().inset(by: -6)) // Tippfläche ~44 pt
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Route zu \(stop.stopName)"))
                    .accessibilityHint(Text("Öffnet Karten mit dem Fussweg"))
                }
                ForEach(groups) { g in
                    let m = Countdown.minutes(g.departure, fetchedAt: state.fetchedAt, now: ctx.date)
                    HStack(spacing: 8) {
                        LineBadge(g.departure.servingLine, minWidth: 34)
                        Text(g.departure.servingLine?.direction ?? "")
                            .font(.system(size: 12)).foregroundStyle(PWA.secondary).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(Countdown.label(m)).font(.system(size: 13, weight: .bold)).monospacedDigit()
                            .foregroundStyle(m.map { $0 <= 1 ? Color.red : $0 <= 4 ? .orange : PWA.label } ?? PWA.secondary)
                    }
                }
                if groups.isEmpty {
                    Text(state.loading ? "Lädt …" : "Keine Abfahrten").font(.system(size: 12)).foregroundStyle(PWA.secondary)
                }
            }
            .padding(10)
            .frame(width: 210, alignment: .leading)
            .pwaCard(radius: 14)
        }
        .accessibilityElement(children: .contain)
    }
}
