import EVAKit
import EVAUI
import SwiftUI

/// Abfahrten einer Haltestelle: Badge, Richtung, Countdown. Die Liste scrollt mit der Digital Crown.
struct WatchStopView: View {
    let stop: Stop
    @Environment(SettingsStore.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @State private var board = DepartureBoard()

    var body: some View {
        let state = board.state(for: stop)
        List {
            if state.departures.isEmpty {
                if state.loading { ProgressView() }
                else if let e = state.error { Text(e).font(.footnote).foregroundStyle(.red) }
                else { Text("Keine passenden Abfahrten gefunden").font(.footnote).foregroundStyle(.secondary) }
            }
            ForEach(DepartureGrouping.group(state.departures)) { g in
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    let m = Countdown.minutes(g.departure, fetchedAt: state.fetchedAt, now: ctx.date)
                    HStack(spacing: 6) {
                        LineBadge(g.departure.servingLine, minWidth: 34).font(.caption)
                        Text(g.departure.servingLine?.direction ?? "").font(.footnote).lineLimit(2)
                        Spacer(minLength: 2)
                        Text(Countdown.label(m, departure: g.departure.departureDate, now: ctx.date)).font(.footnote.bold()).monospacedDigit()
                            .foregroundStyle(Countdown.urgency(m).color)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Linie \(g.departure.servingLine?.displayNumber ?? "") nach \(g.departure.servingLine?.direction ?? ""), \(spokenCountdown(m))"))
                }
                .listRowBackground(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LineStyle.style(for: g.departure.servingLine).backgroundColor.opacity(0.28)))
            }
            if let e = state.error, let at = state.fetchedAt {
                Text("\(e) · Stand \(at.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2).foregroundStyle(.orange)
            }
        }
        .navigationTitle(stop.stopName)
        // Auto-Refresh im eingestellten Intervall, pausiert ausserhalb des Vordergrunds.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await board.fetch(stop, maxDepartures: settings.maxDepartures)
                try? await Task.sleep(for: .seconds(settings.refreshInterval))
            }
        }
    }
}

#Preview {
    NavigationStack { WatchStopView(stop: PreviewSamples.stop) }
        .environment(SettingsStore(persistence: .init(suiteName: "preview-watchstop")))
}
