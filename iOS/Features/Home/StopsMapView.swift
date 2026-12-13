import EVAKit
import EVAUI
import MapKit
import SwiftUI

/// Karte mit dem eigenen Standort, den konfigurierten Haltestellen (mit Abfahrten) und allen anderen Haltestellen im Ausschnitt.
struct StopsMapView: View {
    /// Dieselben Daten wie auf der Startseite, kein zusätzlicher Abruf.
    let board: DepartureBoard

    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @Environment(\.dismiss) private var dismiss
    /// Weitere Haltestellen im sichtbaren Ausschnitt (ohne die gespeicherten).
    @State private var others: [StopResult] = []
    @State private var query: AreaQuery?
    @State private var selected: StopResult?
    @State private var selectedDepartures: [Departure] = []
    @State private var selectedFetchedAt: Date?
    @State private var selectedLoading = false
    /// Abfahrts-Karten erst, wenn der sichtbare Ausschnitt höchstens ~2 km hoch ist.
    @State private var zoomedIn = false
    /// Haltestellen, bei denen der Nutzer die Zoom-Voreinstellung per Tipp umgekehrt hat.
    @State private var flipped: Set<String> = []
    private let zoomThresholdDegrees = 0.018
    /// Darüber (≈ 5 km) wäre die Karte mit Pins überfüllt.
    private let maxSearchSpanDegrees = 0.05

    private struct AreaQuery: Hashable { var lat: Double; var lon: Double; var radius: Int }

    private func select(_ stop: StopResult?) {
        selected = stop; selectedDepartures = []; selectedFetchedAt = nil
    }

    private func loadOthers(_ q: AreaQuery) async {
        try? await Task.sleep(for: .milliseconds(350)) // Entprellen beim Verschieben
        guard !Task.isCancelled else { return }
        guard let found = try? await EFAClient.live.findStops(lat: q.lat, lon: q.lon, radius: q.radius, max: 40) else { return }
        others = found.filter { f in f.lat != nil && !settings.stops.contains { $0.stopId == f.id } }
    }

    private func loadSelected(_ stop: StopResult) async {
        selectedLoading = true; defer { selectedLoading = false }
        guard let all = try? await EFAClient.live.getDepartures(stopId: stop.id), !Task.isCancelled else { return }
        let now = Date()
        selectedDepartures = Array(Countdown.sorted(all, fetchedAt: now).prefix(20))
        selectedFetchedAt = now
    }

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
            Map(initialPosition: .userLocation(fallback: .automatic)) {
                UserAnnotation()
                ForEach(others) { stop in
                    if let la = stop.lat, let lo = stop.lon {
                        let isSelected = selected?.id == stop.id
                        Annotation(stop.name, coordinate: CLLocationCoordinate2D(latitude: la, longitude: lo), anchor: .center) {
                            Button { select(isSelected ? nil : stop) } label: {
                                Image(systemName: "tram.fill").font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(isSelected ? Color.white : PWA.blue)
                                    .frame(width: 26, height: 26)
                                    .background(isSelected ? AnyShapeStyle(PWA.blue) : AnyShapeStyle(.regularMaterial), in: Circle())
                                    .overlay(Circle().stroke(PWA.blue, lineWidth: 1.5))
                                    .contentShape(Circle().inset(by: -9))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(String(localized: "\(stop.name), Abfahrten zeigen")))
                        }
                    }
                }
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
                if ctx.region.span.latitudeDelta <= maxSearchSpanDegrees {
                    // Radius = halbe sichtbare Höhe, 300 m bis 2 km; Mittelpunkt auf ~100 m gerundet (weniger Abrufe).
                    let r = Int(min(2000, max(300, ctx.region.span.latitudeDelta * 111_000 / 2)))
                    query = AreaQuery(lat: (ctx.region.center.latitude * 1000).rounded() / 1000,
                                      lon: (ctx.region.center.longitude * 1000).rounded() / 1000, radius: r)
                } else { query = nil; others = [] }
            }
            .task(id: query) { if let q = query { await loadOthers(q) } }
            .task(id: selected?.id) { if let s = selected { await loadSelected(s) } }
            .safeAreaInset(edge: .bottom) {
                if let stop = selected {
                    SelectedStopPanel(stop: stop, departures: selectedDepartures, fetchedAt: selectedFetchedAt,
                                      loading: selectedLoading,
                                      distanceKm: location.latitude.flatMap { la in location.longitude.flatMap { lo in
                                          stop.lat.flatMap { a in stop.lon.map { Geo.haversineKm(la, lo, a, $0) } } } },
                                      onAdd: {
                                          settings.addStop(stopId: stop.id, stopName: stop.name, lat: stop.lat, lon: stop.lon)
                                          others.removeAll { $0.id == stop.id }; select(nil)
                                      },
                                      onClose: { select(nil) })
                    .padding(.horizontal, 12).padding(.bottom, 8)
                }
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
                        Text(Countdown.label(m, departure: g.departure.departureDate)).font(.system(size: 13, weight: .bold)).monospacedDigit()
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

/// Unten eingeblendete Karte für eine angetippte Haltestelle: nächste Abfahrten, Gehzeit, „Hinzufügen“.
private struct SelectedStopPanel: View {
    let stop: StopResult
    let departures: [Departure]
    let fetchedAt: Date?
    let loading: Bool
    let distanceKm: Double?
    let onAdd: () -> Void
    let onClose: () -> Void

    var body: some View {
        let walk = Reachability.walkMinutes(km: distanceKm)
        let groups = Array(DepartureGrouping.group(Reachability.arrange(departures, walkMinutes: walk, fetchedAt: fetchedAt)).prefix(4))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.name).font(.system(size: 16, weight: .bold)).foregroundStyle(PWA.label).lineLimit(1)
                    if let d = Geo.formatDistance(km: distanceKm) {
                        HStack(spacing: 3) {
                            Text(d)
                            if let w = walk { Text("·"); Image(systemName: "figure.walk").imageScale(.small); Text("\(w) min") }
                        }
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(PWA.secondary)
                    }
                }
                Spacer(minLength: 4)
                Button(action: onAdd) { Label("Hinzufügen", systemImage: "plus") }
                    .buttonStyle(.bordered).controlSize(.small)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 22)).foregroundStyle(PWA.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(Text("Schliessen"))
            }
            ForEach(groups) { g in
                DepartureRowView(group: g, fetchedAt: fetchedAt, showPlatform: false, walkMinutes: walk)
            }
            if groups.isEmpty {
                Text(loading ? "Lädt …" : "Keine Abfahrten").font(.system(size: 13)).foregroundStyle(PWA.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .pwaCard(radius: 18)
    }
}
