import CoreLocation
import EVAKit
import EVAUI
import SwiftUI

/// Vollbild-Abfahrtsmonitor für das Querformat: eine Haltestelle (gewählt oder nächstgelegene).
/// Ruhig und lesbar: Hierarchie über Grösse und Deckkraft, feine Trennlinien, viel Luft.
struct MonitorView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @State private var board = DepartureBoard()
    @State private var stop: Stop?

    private static let rows = 4
    private static let pad = UIDevice.current.userInterfaceIdiom == .pad
    private static let headerHeight: CGFloat = pad ? 136 : 56
    private static let titleSize: CGFloat = pad ? 54 : 22
    private var textColor: Color { Color(hex: settings.monitorText) }
    private var secondary: Color { textColor.opacity(0.6) }

    /// Neu auflösen, wenn sich Wahl, Haltestellen oder der Standort (~100 m) ändern.
    private struct ResolveKey: Hashable {
        var chosen: Stop?
        var lat: Int?
        var lon: Int?
    }

    private var resolveKey: ResolveKey {
        ResolveKey(chosen: settings.monitorStop,
                   lat: location.latitude.map { Int(($0 * 1000).rounded()) },
                   lon: location.longitude.map { Int(($0 * 1000).rounded()) })
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                // 4 Zeilen teilen sich die Resthöhe; Schrift wächst mit (Basis 78 pt Zeilenhöhe).
                // iPad: Zeilenzahl aus der Höhe (4…8), iPhone bleibt bei 4.
                let rows = Self.pad
                    ? min(6, max(Self.rows, Int((geo.size.height - Self.headerHeight) / 190))) : Self.rows
                let rowH = max(48, (geo.size.height - Self.headerHeight) / CGFloat(rows))
                VStack(alignment: .leading, spacing: 0) {
                    header(now: ctx.date)
                    content(now: ctx.date, rowH: rowH, rows: rows)
                }
            }
        }
        // Safe Area (Notch/Dynamic Island, Home-Indikator) bleibt erhalten; zusätzlich Luft für die runden Ecken.
        .padding(.horizontal, Self.pad ? 56 : 12)
        .padding(.vertical, Self.pad ? 0 : 10)
        .background(Color(hex: settings.monitorBackground).ignoresSafeArea())
        .foregroundStyle(textColor)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true; location.start() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task(id: resolveKey) { await resolve() }
        .task(id: stop) {
            guard let stop else { return }
            while !Task.isCancelled {
                await board.fetch(stop, maxDepartures: 10)
                try? await Task.sleep(for: .seconds(settings.refreshInterval))
            }
        }
    }

    private func header(now: Date) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(stop?.stopName ?? " ").font(.system(size: Self.titleSize, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 16)
            Text(now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: Self.titleSize, weight: .medium)).monospacedDigit().foregroundStyle(secondary)
        }
        .frame(height: Self.headerHeight, alignment: .center)
    }

    @ViewBuilder private func content(now: Date, rowH: CGFloat, rows: Int) -> some View {
        if let stop {
            let state = board.state(for: stop)
            if state.departures.isEmpty {
                Text(state.loading ? "Lädt…" : state.error ?? String(localized: "Keine passenden Abfahrten gefunden"))
                    .font(.system(size: 22)).foregroundStyle(secondary).padding(.top, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(state.departures.prefix(rows).enumerated()), id: \.element.id) { i, dep in
                        if i > 0 { Rectangle().fill(.white.opacity(0.14)).frame(height: 1 / UIScreen.main.scale) }
                        row(dep, fetchedAt: state.fetchedAt, now: now, rowH: rowH)
                    }
                }
            }
        } else {
            Text(settings.monitorStop == nil && location.coordinate == nil
                 ? "Standort wird ermittelt…" : "Keine Haltestelle in der Nähe.")
                .font(.system(size: 22)).foregroundStyle(secondary).padding(.top, 8)
        }
    }

    private func row(_ dep: Departure, fetchedAt: Date?, now: Date, rowH: CGFloat) -> some View {
        let k = min(max(rowH / 78, 0.7), Self.pad ? 2.4 : 1.8)
        let m = Countdown.minutes(dep, fetchedAt: fetchedAt, now: now)
        let color: Color = switch Countdown.urgency(m) {
        case .imminent: .red
        case .soon: .orange
        case .unknown: secondary
        case .normal: textColor
        }
        let t = timeParts(m, dep, now)
        return HStack(spacing: 24 * k) {
            LineBadge(dep.servingLine, minWidth: 64).scaleEffect(1.3 * k, anchor: .leading)
                .frame(width: 96 * k, alignment: .leading)
            Text(dep.servingLine?.direction ?? "").font(.system(size: 30 * k, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4 * k) {
                Text(t.value).font(.system(size: 50 * k, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(color)
                    // Ziffern haben rechts Luft: ohne Einheit bündig an den Rand rücken.
                    .padding(.trailing, t.unit == nil && t.value.last?.isNumber == true ? -6 * k : 0)
                if let unit = t.unit { Text(unit).font(.system(size: 22 * k, weight: .medium)).foregroundStyle(secondary) }
            }
            .fixedSize()
        }
        .frame(height: rowH)
        .accessibilityElement(children: .combine)
    }

    /// Zahl gross, Einheit klein; über 60 min bzw. mit «Uhrzeit statt Minuten» die Abfahrtszeit.
    private func timeParts(_ m: Int?, _ dep: Departure, _ now: Date) -> (value: String, unit: String?) {
        guard let m else { return ("—", nil) }
        if m <= 0 { return (String(localized: "Jetzt"), nil) }
        if m > 60 || settings.showClock, let d = dep.departureDate {
            return (d.formatted(date: .omitted, time: .shortened), nil)
        }
        return ("\(m)", "min")
    }

    /// Gewählte Haltestelle, sonst die nächstgelegene (mit deren Filtern, falls konfiguriert).
    private func resolve() async {
        if let s = settings.monitorStop {
            stop = s
            return
        }
        // Effektiv nächste Haltestelle nach Luftlinie, kein Rückfall auf die erste konfigurierte.
        if location.coordinate == nil { stop = nil }
        guard let c = location.coordinate,
              let list = try? await EFAClient.live.findNearestStops(lat: c.lat, lon: c.lon) else { return }
        let here = CLLocation(latitude: c.lat, longitude: c.lon)
        func dist(_ r: StopResult) -> Double {
            guard let la = r.lat, let lo = r.lon else { return .infinity }
            return here.distance(from: CLLocation(latitude: la, longitude: lo))
        }
        guard let n = list.min(by: { dist($0) < dist($1) }) else { return }
        stop = Stop(stopId: n.id, stopName: n.name, lat: n.lat, lon: n.lon)
    }
}
