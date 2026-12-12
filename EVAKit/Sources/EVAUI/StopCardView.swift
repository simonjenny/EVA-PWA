import EVAKit
import SwiftUI

/// Haltestellenkarte (Port von StopCard.vue): Kopf mit Chevron + Entfernung,
/// darunter gefilterte, gruppierte Abfahrten; aufgeklappt alle Abfahrten.
public struct StopCardView: View {
    let stop: Stop
    let state: DepartureBoard.State
    let distanceKm: Double?
    let expanded: Bool
    let onToggle: () -> Void
    /// Titel einer aktuellen Störung an dieser Haltestelle (nil = keine).
    let alert: String?

    public init(stop: Stop, state: DepartureBoard.State, distanceKm: Double?, expanded: Bool,
                alert: String? = nil, onToggle: @escaping () -> Void) {
        self.stop = stop; self.state = state; self.distanceKm = distanceKm
        self.expanded = expanded; self.alert = alert; self.onToggle = onToggle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(PWA.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                    Text(stop.stopName).font(.system(size: 16, weight: .bold)).foregroundStyle(PWA.label).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let d = Geo.formatDistance(km: distanceKm) {
                        Text(d).font(.system(size: 11, weight: .medium)).foregroundStyle(PWA.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(Text(expanded ? "Ausgeklappt" : "Eingeklappt"))
            .accessibilityHint(Text("Zeigt alle Abfahrten"))

            if let alert {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    Text(alert).font(.system(size: 13)).foregroundStyle(PWA.label).lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(10).background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12).padding(.bottom, 8)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("Störung: \(alert)"))
            }
            content.padding(.horizontal, 12).padding(.bottom, 12)
        }
        .pwaCard(tint: lineTints)
    }

    /// Nur die erste Linienfarbe als dezenter Akzent.
    private var lineTints: [Color] {
        var seen: [Color] = []
        for d in state.departures { let c = LineStyle.style(for: d.servingLine).backgroundColor; if !seen.contains(c) { seen.append(c) } }
        return Array(seen.prefix(1))
    }

    @ViewBuilder private var content: some View {
        if expanded {
            if state.allLoading && state.allDepartures.isEmpty {
                SkeletonRows(count: 5)
            } else if state.allDepartures.isEmpty {
                Text("Keine Abfahrten gefunden").font(.system(size: 14)).foregroundStyle(PWA.secondary).padding(.horizontal, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(state.allDepartures) { DepartureRowView(departure: $0, fetchedAt: state.allFetchedAt) }
                }
            }
        } else if state.departures.isEmpty {
            if let e = state.error {
                Text(e).font(.subheadline).foregroundStyle(.red).padding(.horizontal, 4)
            } else if state.loading {
                SkeletonRows(count: 2)
            } else {
                Text("Keine passenden Abfahrten gefunden").font(.system(size: 14)).foregroundStyle(PWA.secondary).padding(.horizontal, 4)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(DepartureGrouping.group(state.departures)) { DepartureRowView(group: $0, fetchedAt: state.fetchedAt) }
                if let e = state.error, let at = state.fetchedAt {
                    // Letzter bekannter Stand bleibt sichtbar.
                    Text("\(e) · Stand \(at.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(.orange).padding(.horizontal, 4)
                }
            }
        }
    }
}
