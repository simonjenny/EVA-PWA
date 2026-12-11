import EVAKit
import EVAUI
import SwiftUI

/// Einstellungen (Port von SettingsView.vue).
struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
              Group {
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

                AssistantSettingsSection()

                Section {
                    Picker("Automatisch aktualisieren", selection: $settings.refreshInterval) {
                        ForEach(SettingsData.refreshChoices, id: \.self) { s in
                            Text(s >= 60 ? "\(s / 60) min" : "\(s) s").tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel(Text("Automatisch aktualisieren"))
                    Picker("Maximale Abfahrten", selection: $settings.maxDepartures) {
                        ForEach(SettingsData.maxDepartureChoices, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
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
              .listRowBackground(PWA.card)
            }
            .pwaScreen("Einstellungen")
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
        .scrollContentBackground(.hidden).pwaPage()
        .toolbar {
            if let stop, !stop.filters.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button("Alle abwählen", role: .destructive) {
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

/// Abschnitt „ÖV-Assistent“: OpenRouter-Key, Modell, Chatverlauf.
struct AssistantSettingsSection: View {
    @Environment(AssistantStore.self) private var store
    var client: OpenRouterClient = .live

    @State private var key = ""
    @State private var reveal = false
    @State private var models: [ModelInfo] = []
    @State private var loading = false
    @State private var error: String?
    @State private var confirmClear = false

    private var options: [ModelInfo] {
        store.model.isEmpty || models.contains { $0.id == store.model } ? models : [ModelInfo(id: store.model, name: store.model)] + models
    }

    var body: some View {
        Section {
            HStack {
                Group {
                    if reveal { TextField("sk-or-…", text: $key) } else { SecureField("sk-or-…", text: $key) }
                }
                .textContentType(.password).textInputAutocapitalization(.never).autocorrectionDisabled()
                .onChange(of: key) { store.setApiKey(key.trimmingCharacters(in: .whitespacesAndNewlines)) }
                Button { reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye") }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(Text(reveal ? "API Key verbergen" : "API Key anzeigen"))
            }
            if !options.isEmpty {
                Picker("Modell", selection: Binding(get: { store.model }, set: { store.setModel($0) })) {
                    if store.model.isEmpty { Text("Modell wählen…").tag("") }
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
            }
            Button {
                Task { await loadModels() }
            } label: {
                HStack { Text(models.isEmpty ? "Modelle laden" : "Modelle neu laden"); if loading { ProgressView() } }
            }
            .disabled(store.apiKey.isEmpty || loading)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            if !store.history.isEmpty {
                Button("Chatverlauf löschen (\(store.history.count))", role: .destructive) { confirmClear = true }
                    .confirmationDialog("Chatverlauf löschen?", isPresented: $confirmClear, titleVisibility: .visible) {
                        Button("Löschen", role: .destructive) { store.clearHistory() }
                    }
            }
        } header: {
            Text("ÖV-Assistent")
        } footer: {
            Text("Der Assistent nutzt OpenRouter (openrouter.ai) mit deinem eigenen API Key. Der Key liegt im Schlüsselbund dieses iPhones; Chat-Nachrichten werden an OpenRouter gesendet. Es werden nur Modelle mit Tool-Unterstützung angezeigt.")
        }
        .onAppear { key = store.apiKey }
    }

    private func loadModels() async {
        loading = true; error = nil
        defer { loading = false }
        do { models = try await client.fetchToolCapableModels(apiKey: store.apiKey) }
        catch { self.error = (error as? LocalizedError)?.errorDescription ?? String(localized: "Modelle konnten nicht geladen werden") }
    }
}
