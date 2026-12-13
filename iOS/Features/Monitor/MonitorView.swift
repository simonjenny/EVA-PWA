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
    private static let headerHeight: CGFloat = 56
    private var textColor: Color { Color(hex: settings.monitorText) }
    private var secondary: Color { textColor.opacity(0.6) }

    /// Neu auflösen, wenn sich Wahl, Haltestellen oder der Standort (~100 m) ändern.
    private struct ResolveKey: Hashable {
        var id: String?
        var stops: [Stop]
        var lat: Int?
        var lon: Int?
    }

    private var resolveKey: ResolveKey {
        ResolveKey(id: settings.monitorStopID, stops: settings.stops,
                   lat: location.latitude.map { Int(($0 * 1000).rounded()) },
                   lon: location.longitude.map { Int(($0 * 1000).rounded()) })
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                // 4 Zeilen teilen sich die Resthöhe; Schrift wächst mit (Basis 78 pt Zeilenhöhe).
                let rowH = max(48, (geo.size.height - Self.headerHeight) / CGFloat(Self.rows))
                VStack(alignment: .leading, spacing: 0) {
                    header(now: ctx.date)
                    content(now: ctx.date, rowH: rowH)
                }
            }
            .padding(.horizontal, 8)
        }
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
            Text(stop?.stopName ?? " ").font(.system(size: 22, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 16)
            Text(now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 22, weight: .medium)).monospacedDigit().foregroundStyle(secondary)
        }
        .frame(height: Self.headerHeight, alignment: .center)
    }

    @ViewBuilder private func content(now: Date, rowH: CGFloat) -> some View {
        if let stop {
            let state = board.state(for: stop)
            if state.departures.isEmpty {
                Text(state.loading ? "Lädt…" : state.error ?? String(localized: "Keine passenden Abfahrten gefunden"))
                    .font(.system(size: 22)).foregroundStyle(secondary).padding(.top, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(state.departures.prefix(Self.rows).enumerated()), id: \.element.id) { i, dep in
                        if i > 0 { Rectangle().fill(.white.opacity(0.14)).frame(height: 1 / UIScreen.main.scale) }
                        row(dep, fetchedAt: state.fetchedAt, now: now, rowH: rowH)
                    }
                }
            }
        } else {
            Text("Keine Haltestelle. Wähle eine in den Einstellungen.")
                .font(.system(size: 22)).foregroundStyle(secondary).padding(.top, 8)
        }
    }

    private func row(_ dep: Departure, fetchedAt: Date?, now: Date, rowH: CGFloat) -> some View {
        let k = min(max(rowH / 78, 0.7), 1.3)
        let m = Countdown.minutes(dep, fetchedAt: fetchedAt, now: now)
        let color: Color = switch Countdown.urgency(m) {
        case .imminent: .red
        case .soon: .orange
        case .unknown: secondary
        case .normal: textColor
        }
        let t = timeParts(m, dep, now)
        return HStack(spacing: 24 * k) {
            LineBadge(dep.servingLine, minWidth: 64).scaleEffect(1.3 * k)
                .frame(width: 96 * k)
            Text(dep.servingLine?.direction ?? "").font(.system(size: 30 * k, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4 * k) {
                Text(t.value).font(.system(size: 50 * k, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(color)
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
        if let id = settings.monitorStopID, let s = settings.stops.first(where: { $0.id == id }) { stop = s; return }
        if let c = location.coordinate,
           let n = try? await EFAClient.live.findNearestStops(lat: c.lat, lon: c.lon).first {
            stop = settings.stops.first { $0.stopId == n.id } ?? Stop(stopId: n.id, stopName: n.name, lat: n.lat, lon: n.lon)
        } else if stop == nil {
            stop = settings.stops.first
        }
    }
}
