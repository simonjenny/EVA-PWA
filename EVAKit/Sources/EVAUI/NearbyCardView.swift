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
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tint)
                        .rotationEffect(.degrees(board.expanded ? 90 : 0))
                    Image(systemName: "mappin.circle.fill").foregroundStyle(.tint).imageScale(.large)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("In deiner Nähe").font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(.tint)
                        Text(stop.name).font(.headline).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let d = Geo.formatDistance(km: distanceKm) {
                        Text(d).font(.caption.weight(.semibold)).foregroundStyle(.tint)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(.tint.opacity(0.12), in: Capsule())
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(minHeight: 44)
                .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.tint, lineWidth: 2))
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
                        VStack(spacing: 6) {
                            ForEach(board.departures) {
                                DepartureRowView(departure: $0, fetchedAt: board.fetchedAt, bordered: true)
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }
}
