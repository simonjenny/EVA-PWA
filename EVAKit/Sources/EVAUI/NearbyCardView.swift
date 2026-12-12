import EVAKit
import SwiftUI

/// „In deiner Nähe“-Karte (Port von NearbyStopCard.vue).
public struct NearbyCardView: View {
    let board: NearbyBoard
    let stop: StopResult
    let distanceKm: Double?
    let onToggle: () -> Void

    public init(board: NearbyBoard, stop: StopResult, distanceKm: Double?, onToggle: @escaping () -> Void) {
        self.board = board; self.stop = stop; self.distanceKm = distanceKm; self.onToggle = onToggle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    Image(systemName: "chevron.right").font(.system(size: 18, weight: .semibold)).foregroundStyle(PWA.blue)
                        .rotationEffect(.degrees(board.expanded ? 90 : 0))
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 20)).foregroundStyle(PWA.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("In deiner Nähe").font(.system(size: 11, weight: .semibold)).tracking(0.5).textCase(.uppercase).foregroundStyle(PWA.blue)
                        Text(stop.name).font(.system(size: 16, weight: .bold)).foregroundStyle(PWA.label).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let d = Geo.formatDistance(km: distanceKm) {
                        Text(d).font(.caption.weight(.semibold)).foregroundStyle(PWA.blue)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(PWA.blue.opacity(0.1), in: Capsule())
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(board.expanded ? "Ausgeklappt" : "Eingeklappt"))

            if board.expanded {
                Group {
                    if board.loading && board.departures.isEmpty {
                        SkeletonRows(count: 5)
                    } else if let e = board.error, board.departures.isEmpty {
                        ErrorBox(e)
                    } else if board.departures.isEmpty {
                        Text("Keine Abfahrten gefunden").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(board.departures.enumerated()), id: \.element.id) { i, dep in
                                if i > 0 { Divider().overlay(PWA.separator.opacity(0.4)) }
                                DepartureRowView(departure: dep, fetchedAt: board.fetchedAt,
                                                 showPlatform: DepartureRowView.hasMultiplePlatforms(board.departures),
                                                 walkMinutes: Reachability.walkMinutes(km: distanceKm))
                            }
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
            }
        }
        .pwaCard(tint: [PWA.blue])
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PWA.blue.opacity(0.6), lineWidth: 1.5))
    }
}
