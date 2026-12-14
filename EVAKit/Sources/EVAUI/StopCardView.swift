import EVAKit
import SwiftUI

/// Haltestellenkarte (Port von StopCard.vue): Kopf mit Chevron + Entfernung,
/// darunter gefilterte, gruppierte Abfahrten; aufgeklappt alle Abfahrten.
public struct StopCardView: View {
    let stop: Stop
    let state: DepartureBoard.State
    let distanceKm: Double?
    /// Gehzeit zur Haltestelle; nicht mehr erreichbare Abfahrten werden durchgestrichen.
    private var walkMinutes: Int? { Reachability.walkMinutes(km: distanceKm) }
    /// Durchstreichen/Ausgrauen nur an der nächstgelegenen Haltestelle; bei den anderen bleibt es bei der Gehzeit im Kopf.
    let isNearest: Bool
    private var reachabilityWalk: Int? { isNearest ? walkMinutes : nil }
    let expanded: Bool
    let onToggle: () -> Void
    /// Aktuelle Störung an dieser Haltestelle (nil = keine). Zeigt nur ein Icon; Details im Sheet.
    let alert: Disruption?
    let onAlert: () -> Void

    public init(stop: Stop, state: DepartureBoard.State, distanceKm: Double?, isNearest: Bool = true, expanded: Bool,
                alert: Disruption? = nil, onAlert: @escaping () -> Void = {}, onToggle: @escaping () -> Void) {
        self.stop = stop; self.state = state; self.distanceKm = distanceKm; self.isNearest = isNearest
        self.expanded = expanded; self.alert = alert; self.onAlert = onAlert; self.onToggle = onToggle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button(action: onToggle) {
                    HStack(spacing: 12) {
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(PWA.secondary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        Text(stop.stopName).font(.system(size: 16, weight: .bold)).foregroundStyle(PWA.label).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let d = Geo.formatDistance(km: distanceKm) {
                            HStack(spacing: 3) {
                                Text(d)
                                if let w = walkMinutes {
                                    Text("·")
                                    Image(systemName: "figure.walk").imageScale(.small)
                                    Text("\(w) min")
                                }
                            }
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(PWA.secondary)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(walkMinutes.map { String(localized: "\(d), \($0) Minuten zu Fuss") } ?? d))
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityValue(Text(expanded ? "Ausgeklappt" : "Eingeklappt"))
                .accessibilityHint(Text("Zeigt alle Abfahrten"))

                if alert != nil {
                    Button(action: onAlert) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 18)).foregroundStyle(.yellow)
                            .frame(width: 64, height: 56)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Störung"))
                    .accessibilityHint(Text("Zeigt die Details der Störung"))
                }
            }
            .padding(.leading, 16).padding(.trailing, alert == nil ? 16 : 0).padding(.top, 4)

            content.padding(.horizontal, 16).padding(.bottom, 8)
        }
        .pwaCard()
    }

    @ViewBuilder private var content: some View {
        if expanded {
            if state.allLoading && state.allDepartures.isEmpty {
                SkeletonRows(count: 5)
            } else if state.allDepartures.isEmpty {
                Text("Keine Abfahrten gefunden").font(.system(size: 14)).foregroundStyle(PWA.secondary).padding(.horizontal, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(state.allDepartures.enumerated()), id: \.element.id) { i, dep in
                        if i > 0 { Divider().overlay(PWA.separator.opacity(0.4)) }
                        DepartureRowView(departure: dep, fetchedAt: state.allFetchedAt,
                                         showPlatform: DepartureRowView.hasMultiplePlatforms(state.allDepartures),
                                         walkMinutes: reachabilityWalk)
                    }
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
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(DepartureGrouping.group(Reachability.arrange(state.departures, walkMinutes: reachabilityWalk, fetchedAt: state.fetchedAt)).enumerated()), id: \.element.id) { i, group in
                    if i > 0 { Divider().overlay(PWA.separator.opacity(0.4)) }
                    DepartureRowView(group: group, fetchedAt: state.fetchedAt,
                                     showPlatform: DepartureRowView.hasMultiplePlatforms(state.departures),
                                     walkMinutes: reachabilityWalk)
                }
                if let e = state.error, let at = state.fetchedAt {
                    // Letzter bekannter Stand bleibt sichtbar.
                    Text("\(e) · Stand \(at.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(.orange).padding(.horizontal, 4)
                }
            }
        }
    }
}
