import EVAKit
import EVAUI
import SwiftUI

/// Verbindungsdetails (Port von TripDetailView.vue): Teilstrecken-Timeline, Störungen, Teilen.
struct TripDetailView: View {
    let trip: Trip
    var origin: StopResult?
    var destination: StopResult?
    var date: Date = Date()

    var body: some View {
        List {
          Group {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(trip.departure?.name ?? "?") → \(trip.arrival?.name ?? "?")").font(.headline)
                    Text("\(trip.departure?.dateTime?.label ?? "–") – \(trip.arrival?.dateTime?.label ?? "–")  ·  \(trip.durationLabel ?? "–")")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            ForEach(Array(trip.legs.enumerated()), id: \.offset) { _, leg in
                LegSection(leg: leg)
            }
          }
          .listRowBackground(PWA.card)
        }
        .scrollContentBackground(.hidden).pwaPage()
        .navigationTitle("Reisedetails")
        .navigationBarTitleDisplayModeInline()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: trip.shareText(shareURL: shareURL), subject: Text("Reiseverbindung")) {
                    Label("Teilen", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    /// Gleiche Query wie die PWA (`/trip/detail?from&to&date&dep`).
    private var shareURL: URL? {
        guard let o = origin, let d = destination else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = EFA.timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        var comps = URLComponents(string: "https://ov.b65.ch/trip/detail")
        comps?.queryItems = [
            .init(name: "from", value: o.id), .init(name: "to", value: d.id),
            .init(name: "date", value: String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)),
            .init(name: "dep", value: trip.departure?.dateTime?.time ?? ""),
        ]
        return comps?.url
    }
}

private struct LegSection: View {
    let leg: TripLeg
    @State private var showStops = false

    var body: some View {
        Section {
            HStack(spacing: 10) {
                if leg.isWalk {
                    Image(systemName: "figure.walk").frame(minWidth: 36)
                    Text(leg.timeMinute.map { "Fussweg · \($0) Min." } ?? "Fussweg")
                } else {
                    LineBadge(line: leg.line.isEmpty ? leg.modeLabel : leg.line, style: leg.style)
                    VStack(alignment: .leading) {
                        Text(leg.modeLabel).font(.caption).foregroundStyle(.secondary)
                        if !leg.destination.isEmpty { Text("→ \(leg.destination)").font(.subheadline) }
                    }
                }
            }
            .accessibilityElement(children: .combine)
            if let p = leg.departure { pointRow(p, symbol: "circle") }
            if !leg.intermediateStops.isEmpty {
                DisclosureGroup(isExpanded: $showStops) {
                    ForEach(Array(leg.intermediateStops.enumerated()), id: \.offset) { _, s in
                        Text(s.name).font(.subheadline).foregroundStyle(.secondary)
                    }
                } label: { Text("\(leg.intermediateStops.count) Zwischenhalte") }
            }
            if let p = leg.arrival, leg.points.count > 1 { pointRow(p, symbol: "circle.fill") }
            ForEach(Array(leg.disruptions.enumerated()), id: \.offset) { _, d in
                DisclosureGroup {
                    if !d.text.isEmpty { Text(d.text).font(.footnote) }
                } label: {
                    Label(d.title, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        }
    }

    private func pointRow(_ p: TripPoint, symbol: String) -> some View {
        HStack {
            Image(systemName: symbol).imageScale(.small).foregroundStyle(leg.style.backgroundColor)
            Text(p.dateTime?.label ?? "–").monospacedDigit().bold()
            if let t = p.dateTime, t.delayMinutes > 0 { Text("+\(t.delayMinutes)").font(.caption.bold()).foregroundStyle(.red) }
            Text(p.name)
            Spacer()
            if !p.platform.isEmpty { Text("Gl. \(p.platform)").font(.caption).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        TripDetailView(trip: PreviewData.trip)
    }
}

enum PreviewData {
    static let trip: Trip = {
        let json = """
        {"duration":"00:08","legs":[{"mode":{"type":"4","number":"10","destination":"Dornach, Bahnhof"},"timeMinute":"1",
        "points":[{"name":"Aeschenplatz","usage":"departure","dateTime":{"date":"12.12.2026","time":"08:56"}},
                  {"name":"Bahnhof SBB","usage":"arrival","dateTime":{"date":"12.12.2026","time":"08:57"}}]},
        {"mode":{"type":"99"},"timeMinute":"7","points":[{"name":"Bahnhof SBB","usage":"departure","dateTime":{"date":"12.12.2026","time":"08:57"}},
                  {"name":"Basel SBB","usage":"arrival","dateTime":{"date":"12.12.2026","time":"09:04"}}]}]}
        """
        return try! JSONDecoder().decode(Trip.self, from: Data(json.utf8))
    }()
}
