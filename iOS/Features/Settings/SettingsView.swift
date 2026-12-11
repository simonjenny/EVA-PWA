import EVAKit
import EVAUI
import SwiftUI

/// Einstellungen (Port von SettingsView.vue ohne den ÖV-Assistenten).
struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section("Darstellung") {
                    Picker("Erscheinungsbild", selection: $settings.appearance) {
                        Text("System").tag(Appearance.system)
                        Text("Hell").tag(Appearance.light)
                        Text("Dunkel").tag(Appearance.dark)
                    }
                }

                Section {
                    if let home = settings.homeStop {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(home.stopName)
                                Text("Heimhaltestelle").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Entfernen", role: .destructive) { settings.setHomeStop(nil) }
                                .frame(minHeight: 44)
                        }
                    } else {
                        StopSearchView(placeholder: "Heimhaltestelle suchen…") { r in
                            settings.setHomeStop(Stop(stopId: r.id, stopName: r.name, lat: r.lat, lon: r.lon))
                        }
                    }
                } header: {
                    Text("Reiseplaner")
                } footer: {
                    Text("Wird als Startpunkt für die Reiseplanung verwendet. Wenn du eine Reise planst, wird diese Haltestelle automatisch als Abfahrtsort vorgeschlagen.")
                }

                Section {
                    Picker("Automatisch aktualisieren", selection: $settings.refreshInterval) {
                        ForEach(SettingsData.refreshChoices, id: \.self) { s in
                            Text(s >= 60 ? "\(s / 60) min" : "\(s) s").tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel(Text("Automatisch aktualisieren"))
                    Stepper("Maximale Abfahrten: \(settings.maxDepartures)",
                            value: $settings.maxDepartures, in: SettingsData.maxDeparturesRange)
                } header: {
                    Text("Abfahrten")
                } footer: {
                    Text("Kürzere Intervalle zeigen aktuellere Daten, verbrauchen aber mehr Akku. Die maximale Anzahl gilt für alle Haltestellen, auch die Haltestelle in deiner Nähe.")
                }

                Section("Haltestelle hinzufügen") {
                    StopSearchView(placeholder: "Haltestelle suchen…") { r in
                        settings.addStop(stopId: r.id, stopName: r.name, lat: r.lat, lon: r.lon)
                    }
                }

                Section {
                    ForEach(settings.stops) { stop in
                        NavigationLink {
                            StopFilterView(stopID: stop.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stop.stopName)
                                Text(stop.filters.isEmpty ? "Alle Linien" : "\(stop.filters.count) Linien ausgewählt")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44, alignment: .leading)
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { settings.removeStop(id: settings.stops[i].id) }
                    }
                } header: {
                    Text("Haltestellen")
                } footer: {
                    if settings.stops.isEmpty {
                        Text("Suche nach einer Haltestelle, um sie den Abfahrten hinzuzufügen.")
                    }
                }

                DataSection()
            }
            .navigationTitle("Einstellungen")
        }
    }
}

/// Linien-/Richtungsfilter einer Haltestelle (Filter-Panel aus SettingsView.vue).
struct StopFilterView: View {
    let stopID: String
    var client: EFAClient = .live

    @Environment(SettingsStore.self) private var settings
    @State private var lines: [LineDirection] = []
    @State private var loading = true
    @State private var error: String?

    private var stop: Stop? { settings.stops.first { $0.id == stopID } }

    var body: some View {
        List {
            if let stop {
                Section {
                    if loading {
                        HStack(spacing: 8) { ProgressView(); Text("Linien werden geladen…").foregroundStyle(.secondary) }
                    } else if let error {
                        ErrorBox(error) { Task { await load(stop) } }
                    } else if lines.isEmpty {
                        Text("Keine Linien gefunden").foregroundStyle(.secondary)
                    }
                    ForEach(lines) { entry in
                        let selected = stop.filters.contains { $0.line == entry.line && $0.direction == entry.direction }
                        Button {
                            settings.toggleFilter(stopID: stop.id, line: entry.line, direction: entry.direction)
                        } label: {
                            HStack(spacing: 12) {
                                LineBadge(line: entry.line.isEmpty ? "?" : entry.line,
                                          style: LineStyle.style(number: entry.line, motType: entry.motType), minWidth: 44)
                                Text(entry.direction).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                            }
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                } footer: {
                    Text("Ohne Auswahl werden alle Linien angezeigt.")
                }
            }
        }
        .navigationTitle(stop?.stopName ?? "")
        .toolbar {
            if let stop, !stop.filters.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button("Alle zurücksetzen", role: .destructive) {
                        for f in stop.filters { settings.removeFilter(stopID: stop.id, filterID: f.id) }
                    }
                }
            }
        }
        .task { if let stop { await load(stop) } }
    }

    private func load(_ stop: Stop) async {
        loading = true; error = nil
        do { lines = try await client.getAvailableLines(stopId: stop.stopId) }
        catch { self.error = String(localized: "Linien konnten nicht geladen werden") }
        loading = false
    }
}

#Preview {
    SettingsView().environment(SettingsStore(persistence: .init(suiteName: "preview-settings")))
}
