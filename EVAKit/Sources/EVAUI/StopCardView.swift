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

    public init(stop: Stop, state: DepartureBoard.State, distanceKm: Double?, expanded: Bool, onToggle: @escaping () -> Void) {
        self.stop = stop; self.state = state; self.distanceKm = distanceKm
        self.expanded = expanded; self.onToggle = onToggle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                    Text(stop.stopName).font(.headline).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    if let d = Geo.formatDistance(km: distanceKm) {
                        Text(d).font(.caption.weight(.medium)).foregroundStyle(.secondary)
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

            content.padding(.horizontal, 12).padding(.bottom, 12)
        }
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder private var content: some View {
        if expanded {
            if state.allLoading && state.allDepartures.isEmpty {
                SkeletonRows(count: 5)
            } else if state.allDepartures.isEmpty {
                Text("Keine Abfahrten gefunden").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 4)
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
                Text("Keine passenden Abfahrten gefunden").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 4)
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
