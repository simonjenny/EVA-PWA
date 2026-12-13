import EVAKit
import EVAUI
import MapKit
import SwiftUI

/// Karte der gewählten Verbindung (iPad): Linie durch alle Ein-/Ausstiege, Start und Ziel markiert.
struct TripRouteMap: View {
    let trip: Trip

    var body: some View {
        if trip.legs.contains(where: { $0.path.count > 1 }) { pathMap } else { StopsRouteMap(key: trip.id, stops: stops) }
    }

    /// Echter Verlauf der Teilstrecken (Gehwege gestrichelt, Fahrten in Blau), Ein-/Ausstiege markiert.
    @State private var position: MapCameraPosition = .automatic
    private func c(_ t: TripCoord) -> CLLocationCoordinate2D { .init(latitude: t.lat, longitude: t.lon) }

    private var pathMap: some View {
        let legs = trip.legs.filter { $0.path.count > 1 }
        let marks: [(name: String, c: CLLocationCoordinate2D)] = legs.enumerated().flatMap { i, l -> [(String, CLLocationCoordinate2D)] in
            var m = [(l.points.first?.name ?? "", c(l.path.first!))]
            if i == legs.count - 1 { m.append((l.points.last?.name ?? "", c(l.path.last!))) }
            return m
        }
        return Map(position: $position) {
            ForEach(Array(legs.enumerated()), id: \.offset) { _, l in
                MapPolyline(coordinates: l.path.map(c))
                    .stroke(l.isWalk ? Color.gray : PWA.blue,
                            style: StrokeStyle(lineWidth: l.isWalk ? 4 : 5, lineCap: .round, lineJoin: .round,
                                               dash: l.isWalk ? [1, 8] : []))
            }
            ForEach(Array(marks.enumerated()), id: \.offset) { i, p in
                let end = i == 0 || i == marks.count - 1
                Annotation(end ? p.name : "", coordinate: p.c, anchor: .center) {
                    Circle().fill(end ? PWA.blue : Color.white)
                        .frame(width: end ? 16 : 10, height: end ? 16 : 10)
                        .overlay(Circle().stroke(end ? Color.white : PWA.blue, lineWidth: end ? 3 : 2.5))
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .task(id: trip.id) { fit(legs.flatMap(\.path)) }
    }

    private func fit(_ pts: [TripCoord]) {
        let rect = pts.reduce(MKMapRect.null) { r, p in
            let q = MKMapPoint(c(p)); return r.union(MKMapRect(x: q.x, y: q.y, width: 0, height: 0))
        }
        guard !rect.isNull else { return }
        let pad = max(rect.width, rect.height, 1500) * 0.2
        withAnimation(.easeInOut(duration: 0.6)) { position = .rect(rect.insetBy(dx: -pad, dy: -pad)) }
    }

    private var stops: [(id: String, name: String)] {
        var out: [(id: String, name: String)] = []
        for leg in trip.legs {
            for p in [leg.points.first, leg.points.last].compactMap({ $0 }) {
                guard let id = p.stopId, out.last?.id != id else { continue }
                out.append((id, p.name))
            }
        }
        return out
    }
}

/// Vorschau vor dem Suchen (iPad): Start und Ziel verbunden, Karte zoomt auf beide.
struct RoutePreviewMap: View {
    let origin: StopResult
    let destination: StopResult

    var body: some View {
        StopsRouteMap(key: origin.id + ">" + destination.id,
                      stops: [(origin.id, origin.name), (destination.id, destination.name)])
    }
}

/// Linie durch Haltestellen (Koordinaten per Abruf), Anfang und Ende hervorgehoben, Ausschnitt passt sich an.
private struct StopsRouteMap: View {
    let key: String
    let stops: [(id: String, name: String)]
    @State private var coords: [(name: String, c: CLLocationCoordinate2D)] = []
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            if coords.count > 1 {
                MapPolyline(coordinates: coords.map(\.c))
                    .stroke(PWA.blue, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            ForEach(Array(coords.enumerated()), id: \.offset) { i, p in
                let end = i == 0 || i == coords.count - 1
                Annotation(end ? p.name : "", coordinate: p.c, anchor: .center) {
                    Circle().fill(end ? PWA.blue : Color.white)
                        .frame(width: end ? 16 : 10, height: end ? 16 : 10)
                        .overlay(Circle().stroke(end ? Color.white : PWA.blue, lineWidth: end ? 3 : 2.5))
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .task(id: key) { await load() }
    }

    private func load() async {
        coords = []
        let ids = stops.map { ($0.id, $0.name) }
        var out: [(String, CLLocationCoordinate2D)?] = Array(repeating: nil, count: ids.count)
        await withTaskGroup(of: (Int, CLLocationCoordinate2D?).self) { g in
            for (i, e) in ids.enumerated() {
                g.addTask {
                    let c = await EFAClient.live.resolveStopCoords(stopId: e.0)
                    return (i, c.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) })
                }
            }
            for await (i, c) in g { if let c { out[i] = (ids[i].1, c) } }
        }
        coords = out.compactMap { $0 }.map { (name: $0.0, c: $0.1) }
        guard !coords.isEmpty else { return }
        let rect = coords.reduce(MKMapRect.null) { r, p in
            let pt = MKMapPoint(p.c)
            return r.union(MKMapRect(x: pt.x, y: pt.y, width: 0, height: 0))
        }
        let pad = max(rect.width, rect.height, 1500) * 0.35
        withAnimation(.easeInOut(duration: 0.6)) {
            position = .rect(rect.insetBy(dx: -pad, dy: -pad))
        }
    }
}
