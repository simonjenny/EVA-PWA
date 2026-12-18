import EVAKit
import EVAUI
import MapKit
import SwiftUI

/// Karte mit dem eigenen Standort, den konfigurierten Haltestellen (mit Abfahrten) und allen anderen Haltestellen im Ausschnitt.
struct StopsMapView: View {
    /// Dieselben Daten wie auf der Startseite, kein zusätzlicher Abruf.
    let board: DepartureBoard
    /// Dauerhaft neben der Liste (iPad): ohne Titel und «Fertig».
    var embedded = false
    /// Haltestelle, auf die die Karte zoomt (wenn gesetzt).
    var focus: Stop?
    /// Reiseplaner (iPad): statt «Hinzufügen» zwei Knöpfe «Von hier» / «Nach hier». `true` = Start.
    var onPick: ((StopResult, Bool) -> Void)?
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)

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
    @State private var loadFailed = false
    /// Darüber (≈ 5 km) wäre die Karte mit Pins überfüllt.
    private let maxSearchSpanDegrees = 0.05

    private struct AreaQuery: Hashable { var lat: Double; var lon: Double; var radius: Int }

    private func select(_ stop: StopResult?) {
        selected = stop; selectedDepartures = []; selectedFetchedAt = nil
    }

    private func loadOthers(_ q: AreaQuery) async {
        try? await Task.sleep(for: .milliseconds(350)) // Entprellen beim Verschieben
        guard !Task.isCancelled else { return }
        guard let found = try? await EFAClient.live.findStops(lat: q.lat, lon: q.lon, radius: q.radius, max: 40) else {
            if !Task.isCancelled { loadFailed = true }
            return
        }
        loadFailed = false
        others = found.filter { f in f.lat != nil && !settings.stops.contains { $0.stopId == f.id } }
    }

    private func loadSelected(_ stop: StopResult) async {
        selectedLoading = true; defer { selectedLoading = false }
        guard let all = try? await EFAClient.live.getDepartures(stopId: stop.id), !Task.isCancelled else {
            if !Task.isCancelled { loadFailed = true }
            return
        }
        loadFailed = false
        let now = Date()
        selectedDepartures = Array(Countdown.sorted(all, fetchedAt: now).prefix(20))
        selectedFetchedAt = now
    }

    private var located: [(stop: Stop, coordinate: CLLocationCoordinate2D)] {
        settings.stops.compactMap { s in
            guard let la = s.lat, let lo = s.lon else { return nil }
            return (s, CLLocationCoordinate2D(latitude: la, longitude: lo))
        }
    }

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                UserAnnotation()
                ForEach(others) { stop in
                    if let la = stop.lat, let lo = stop.lon {
                        let isSelected = selected?.id == stop.id
                        Annotation(stop.name, coordinate: CLLocationCoordinate2D(latitude: la, longitude: lo), anchor: .center) {
                            Button { select(isSelected ? nil : stop) } label: {
                                Image(systemName: "tram.fill").scaledFont(11, weight: .semibold)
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
                    let isSelected = selected?.id == item.stop.stopId
                    Annotation(item.stop.stopName, coordinate: item.coordinate, anchor: .center) {
                        Button {
                            select(isSelected ? nil : StopResult(id: item.stop.stopId, name: item.stop.stopName,
                                                                 lat: item.coordinate.latitude, lon: item.coordinate.longitude))
                        } label: {
                            Image(systemName: "tram.fill").scaledFont(14, weight: .semibold).foregroundStyle(.white)
                                .frame(width: 32, height: 32).background(PWA.blue, in: Circle())
                                .overlay(Circle().stroke(.white, lineWidth: isSelected ? 3 : 0))
                                .contentShape(Circle().inset(by: -6))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(String(localized: "\(item.stop.stopName), Abfahrten zeigen")))
                    }
                }
            }
            .onMapCameraChange(frequency: .continuous) { ctx in
                if ctx.region.span.latitudeDelta <= maxSearchSpanDegrees {
                    // Radius = halbe sichtbare Höhe, 300 m bis 2 km; Mittelpunkt auf ~100 m gerundet (weniger Abrufe).
                    let r = Int(min(2000, max(300, ctx.region.span.latitudeDelta * 111_000 / 2)))
                    query = AreaQuery(lat: (ctx.region.center.latitude * 1000).rounded() / 1000,
                                      lon: (ctx.region.center.longitude * 1000).rounded() / 1000, radius: r)
                } else { query = nil; others = [] }
            }
            .onChange(of: focus?.id) {
                if let la = focus?.lat, let lo = focus?.lon {
                    withMotion(.easeInOut(duration: 0.6)) {
                        position = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: la, longitude: lo),
                                                              span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)))
                    }
                }
            }
            .task(id: query) { if let q = query { await loadOthers(q) } }
            .task(id: selected?.id) { if let s = selected { await loadSelected(s) } }
            .safeAreaInset(edge: .bottom) {
                if let stop = selected {
                    SelectedStopPanel(stop: stop, departures: selectedDepartures, fetchedAt: selectedFetchedAt,
                                      loading: selectedLoading,
                                      distanceKm: location.latitude.flatMap { la in location.longitude.flatMap { lo in
                                          stop.lat.flatMap { a in stop.lon.map { Geo.haversineKm(la, lo, a, $0) } } } },
                                      isOwn: settings.stops.contains { $0.stopId == stop.id },
                                      onAdd: {
                                          settings.addStop(stopId: stop.id, stopName: stop.name, lat: stop.lat, lon: stop.lon)
                                          others.removeAll { $0.id == stop.id }; select(nil)
                                      },
                                      onPick: onPick.map { cb in { asOrigin in cb(stop, asOrigin); select(nil) } },
                                      onClose: { select(nil) })
                    .padding(.horizontal, 12).padding(.bottom, embedded ? 96 : 8) // iPad: über der schwebenden Tab-Bar
                }
            }
            .overlay(alignment: .top) {
                if loadFailed {
                    Label("Daten nicht verfügbar. Bitte Verbindung prüfen.", systemImage: "wifi.exclamationmark")
                        .scaledFont(13, weight: .medium).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule()).padding(.top, 8)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .mapControls { MapUserLocationButton(); MapCompass() }
            .navigationTitle("Karte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if !embedded { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } } }
            .toolbar(embedded ? .hidden : .automatic, for: .navigationBar)
        }
    }
}

/// Unten eingeblendete Karte für eine angetippte Haltestelle: nächste Abfahrten, Gehzeit, „Hinzufügen“.
private struct SelectedStopPanel: View {
    let stop: StopResult
    let departures: [Departure]
    let fetchedAt: Date?
    let loading: Bool
    let distanceKm: Double?
    let isOwn: Bool
    let onAdd: () -> Void
    let onPick: ((Bool) -> Void)?
    let onClose: () -> Void

    /// Öffnet Karten mit der Fusswegroute zur Haltestelle.
    private func openWalkingRoute() {
        guard let la = stop.lat, let lo = stop.lon else { return }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: la, longitude: lo)))
        item.name = stop.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }

    var body: some View {
        let walk = Reachability.walkMinutes(km: distanceKm)
        let groups = Array(DepartureGrouping.group(Reachability.arrange(departures, walkMinutes: walk, fetchedAt: fetchedAt)).prefix(4))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.name).scaledFont(16, weight: .bold).foregroundStyle(PWA.label).lineLimit(1)
                    if let d = Geo.formatDistance(km: distanceKm) {
                        HStack(spacing: 3) {
                            Text(d)
                            if let w = walk { Text("·"); Image(systemName: "figure.walk").imageScale(.small); Text("\(w) min") }
                        }
                        .scaledFont(11, weight: .medium).foregroundStyle(PWA.secondary)
                    }
                }
                Spacer(minLength: 4)
                if let onPick {
                    Button { onPick(true) } label: { Text("Von hier") }.buttonStyle(.bordered).controlSize(.small)
                    Button { onPick(false) } label: { Text("Nach hier") }.buttonStyle(.borderedProminent).controlSize(.small)
                } else if isOwn {
                    Button(action: openWalkingRoute) { Label("Route", systemImage: "figure.walk") }
                        .buttonStyle(.bordered).controlSize(.small)
                } else {
                    Button(action: onAdd) { Label("Hinzufügen", systemImage: "plus") }
                        .buttonStyle(.bordered).controlSize(.small)
                }
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").scaledFont(22).foregroundStyle(PWA.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(Text("Schliessen"))
            }
            ForEach(groups) { g in
                DepartureRowView(group: g, fetchedAt: fetchedAt, showPlatform: false, walkMinutes: walk)
            }
            if groups.isEmpty {
                Text(loading ? "Lädt …" : "Keine Abfahrten").scaledFont(13).foregroundStyle(PWA.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .pwaCard(radius: 18)
    }
}
