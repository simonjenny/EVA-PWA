import EVAKit
import EVAUI
import SwiftUI

/// Einstellungen: Übersicht mit Gruppen wie in der iOS-Einstellungen-App, Details auf Unterseiten.
struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.colorScheme) private var scheme
    @State private var showExport = false
    @State private var showImport = false

    private enum Page: Hashable { case departures, monitor, assistant, fare }

    @State private var selection: Page = .departures
    @State private var wide = false

    var body: some View {
        GeometryReader { geo in
            let isWide = UIDevice.current.userInterfaceIdiom == .pad && geo.size.width > 700
            Group {
                if isWide {
                    // Wie die Einstellungen-App auf dem iPad: links die Liste, rechts die gewählte Seite.
                    HStack(spacing: 0) {
                        hub.frame(width: 380)
                        Rectangle().fill(PWA.separator.opacity(0.4)).frame(width: 0.5).ignoresSafeArea()
                        NavigationStack { pageView(selection) }.id(selection)
                    }
                    .pwaPage()
                } else {
                    NavigationStack {
                        hub
                            .navigationDestination(for: Page.self) { pageView($0) }
                    }
                }
            }
            .onChange(of: isWide, initial: true) { wide = isWide }
        }
        .sheet(isPresented: $showExport) { ExportSheet() }
        .sheet(isPresented: $showImport) { ImportSheet() }
    }

    @ViewBuilder private func pageView(_ page: Page) -> some View {
        switch page {
        case .departures: DeparturesSettingsPage()
        case .monitor: MonitorSettingsPage()
        case .assistant: AssistantSettingsPage()
        case .fare: FareSettingsPage()
        }
    }

    private var hub: some View {
        @Bindable var settings = settings
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader("Einstellungen")

                SettingsCard {
                    HStack(spacing: 12) {
                        IconTile("moon.fill", .indigo)
                        Toggle("Dark Mode", isOn: Binding(
                            get: { settings.appearance == .dark || (settings.appearance == .system && scheme == .dark) },
                            set: { settings.appearance = $0 ? .dark : .light }))
                            .font(.system(size: 16, weight: .medium)).foregroundStyle(PWA.label)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 52)
                }

                HomeStopCard()

                SettingsCard {
                    hubRow(.departures, "clock.fill", .teal, "Abfahrten",
                           detail: settings.stops.isEmpty ? nil : "\(settings.stops.count)")
                    hubDivider
                    hubRow(.monitor, "rectangle.landscape.rotate", .orange, "Abfahrtsmonitor",
                           detail: settings.monitorEnabled ? String(localized: "Ein") : String(localized: "Aus"))
                }

                SettingsCard {
                    hubRow(.fare, "ticket.fill", .green, "Billett & Abos", detail: nil)
                }

                SettingsCard {
                    hubRow(.assistant, "sparkles", .purple, "ÖV-Assistent", detail: nil)
                }

                SettingsCard(footer: "Haltestellen und Einstellungen werden über iCloud automatisch zwischen deinen Geräten mit derselben Apple-ID abgeglichen. Teilen und Importieren brauchst du für andere Personen oder die Web-App.") {
                    actionRow("qrcode", .gray, "Haltestellen teilen") { showExport = true }
                    hubDivider
                    actionRow("square.and.arrow.down", .gray, "Haltestellen importieren") { showImport = true }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 32)
            .readableColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .pwaPage()
    }

    private var hubDivider: some View { Divider().overlay(PWA.separator.opacity(0.4)).padding(.leading, 58) }

    private func hubRow(_ page: Page, _ symbol: String, _ tint: Color, _ title: LocalizedStringKey, detail: String?) -> some View {
        let on = wide && selection == page
        let label = HStack(spacing: 12) {
            IconTile(symbol, tint)
            Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(on ? .white : PWA.label)
            Spacer(minLength: 8)
            if let detail {
                Text(detail).font(.system(size: 15)).foregroundStyle(on ? .white.opacity(0.8) : PWA.secondary).lineLimit(1)
            }
            if !wide {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PWA.secondary.opacity(0.6))
            }
        }
        .padding(.horizontal, wide ? 12 : 16).frame(minHeight: 52).contentShape(Rectangle())
        .background {
            if on { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(PWA.blue).padding(.horizontal, 6).padding(.vertical, 2) }
        }
        .padding(.horizontal, wide ? 4 : 0)
        return Group {
            if wide { Button { selection = page } label: { label }.buttonStyle(.plain) }
            else { NavigationLink(value: page) { label }.buttonStyle(.plain) }
        }
    }

    private func actionRow(_ symbol: String, _ tint: Color, _ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(symbol, tint)
                Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(PWA.label)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Farbige Symbolkachel wie in den iOS-Einstellungen.
private struct IconTile: View {
    let symbol: String
    let tint: Color
    init(_ symbol: String, _ tint: Color) { self.symbol = symbol; self.tint = tint }
    var body: some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Unterseite: native Titelleiste mit Zurück-Taste, gleiche Karten wie zuvor.
private struct SettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { content }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
                .readableColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .pwaPage()
    }
}

private struct FareSettingsPage: View {
    @Environment(SettingsStore.self) private var settings
    var body: some View {
        @Bindable var settings = settings
        SettingsPage(title: "Billett & Abos") {
            SettingsCard("Alter", footer: "Kinder von 6 bis 16 und Halbtax zahlen den reduzierten Tarif, Kinder bis 6 fahren gratis. Jugendliche (bis 25) zahlen beim Einzelbillett den Erwachsenenpreis.") {
                Picker("Alter", selection: $settings.fareProfile.age) {
                    Text("Erwachsen").tag(FareProfile.Age.adult)
                    Text("Jugendlich").tag(FareProfile.Age.youth)
                    Text("Kind").tag(FareProfile.Age.child)
                }
                .pickerStyle(.segmented).padding(12)
            }
            SettingsCard("Abos", footer: "GA und U-Abo gelten im gesamten TNW-Gebiet, in Deutschland nur das U-Abo in den RVL-Zonen 1–3. Mit Junior-/Kinder-Mitfahrkarte fahren Kinder von 6 bis 16 gratis mit.") {
                row("GA", $settings.fareProfile.hasGA)
                row("U-Abo (TNW)", $settings.fareProfile.hasUAbo)
                row("Halbtax", $settings.fareProfile.hasHalbtax)
                row("Junior-/Kinder-Mitfahrkarte", $settings.fareProfile.hasJuniorCard)
            }
            SettingsCard("Ich reise oft mit") {
                row("Kind (6–16)", $settings.fareProfile.withChild)
                row("Hund", $settings.fareProfile.withDog)
            }
        }
    }
    private func row(_ title: LocalizedStringKey, _ on: Binding<Bool>) -> some View {
        Toggle(title, isOn: on)
            .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
            .padding(.horizontal, 16).frame(minHeight: 52)
    }
}

private struct DeparturesSettingsPage: View {
    @Environment(SettingsStore.self) private var settings
    var body: some View {
        @Bindable var settings = settings
        SettingsPage(title: "Abfahrten") {
            SettingsCard("Automatisch aktualisieren", footer: "Lege fest, wie oft die Abfahrtszeiten im Hintergrund aktualisiert werden. Kürzere Intervalle zeigen aktuellere Daten, verbrauchen aber mehr Akku.") {
                ChoiceRow(options: SettingsData.refreshChoices, selection: $settings.refreshInterval) {
                    $0 >= 60 ? "\($0 / 60) min" : "\($0) s"
                }
            }
            SettingsCard {
                Toggle("Uhrzeit statt Minuten", isOn: $settings.showClock)
                    .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                    .padding(.horizontal, 16).frame(minHeight: 56)
            }
            SettingsCard("Maximale Abfahrten", footer: "Bestimmt, wie viele Abfahrten pro Haltestelle angezeigt werden. Diese Einstellung gilt für alle Haltestellen, einschliesslich der Haltestelle in deiner Nähe.") {
                ChoiceRow(options: SettingsData.maxDepartureChoices, selection: $settings.maxDepartures) { "\($0)" }
            }
            SettingsCard("Haltestelle hinzufügen") {
                StopSearchView(placeholder: "Haltestelle suchen…") { r in
                    settings.addStop(stopId: r.id, stopName: r.name, lat: r.lat, lon: r.lon)
                }
            }
            ForEach(settings.stops) { StopConfigCard(stopID: $0.id) }
            if settings.stops.isEmpty {
                Text("Suche nach einer Haltestelle um sie den Abfahrten hinzuzufügen.")
                    .font(.system(size: 14)).foregroundStyle(PWA.secondary)
                    .frame(maxWidth: .infinity).padding(.top, 4)
            }
        }
    }
}

private struct MonitorSettingsPage: View {
    @Environment(SettingsStore.self) private var settings
    var body: some View {
        @Bindable var settings = settings
        SettingsPage(title: "Abfahrtsmonitor") {
            SettingsCard(footer: "Dreh das iPhone ins Querformat, um die Abfahrten gross und bildschirmfüllend zu sehen. Linien und Richtungen stammen aus den Filtern der gewählten Haltestelle.") {
                Toggle("Im Querformat anzeigen", isOn: $settings.monitorEnabled)
                    .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                    .padding(.horizontal, 16).frame(minHeight: 56)
            }
            if settings.monitorEnabled {
                if settings.monitorStop != nil {
                    StopConfigCard(stopID: "", monitor: true)
                } else {
                    SettingsCard("Haltestelle", footer: "Der Monitor zeigt die nächstgelegene Haltestelle an deinem Standort, ohne Filter. Wähle eine andere Haltestelle, um Linien und Richtungen festzulegen.") {
                        HStack(spacing: 8) {
                            Image(systemName: "location.fill").font(.system(size: 14)).foregroundStyle(PWA.blue)
                            Text("Nächstgelegene Haltestelle").font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 48)
                        StopSearchView(placeholder: "Andere Haltestelle suchen…", onSelect: { r in
                            settings.monitorStop = Stop(stopId: r.id, stopName: r.name, lat: r.lat, lon: r.lon)
                        }, maxResults: 5)
                    }
                }
                SectionLabel("Vorschau").padding(.top, 8)
                MonitorPreview(background: Color(hex: settings.monitorBackground), text: Color(hex: settings.monitorText))
                SettingsCard {
                    ColorPicker("Hintergrund", selection: color(\.monitorBackground), supportsOpacity: false)
                        .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                        .padding(.horizontal, 16).frame(minHeight: 56)
                    Divider().overlay(PWA.separator.opacity(0.4))
                    ColorPicker("Schrift", selection: color(\.monitorText), supportsOpacity: false)
                        .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                        .padding(.horizontal, 16).frame(minHeight: 56)
                    if settings.monitorBackground != "000000" || settings.monitorText != "FFFFFF" {
                        Divider().overlay(PWA.separator.opacity(0.4))
                        Button("Farben zurücksetzen") {
                            settings.monitorBackground = "000000"; settings.monitorText = "FFFFFF"
                        }
                        .font(.system(size: 15.2, weight: .medium)).tint(PWA.blue)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).frame(minHeight: 56)
                    }
                }
            }
        }
    }

    private func color(_ key: ReferenceWritableKeyPath<SettingsStore, String>) -> Binding<Color> {
        Binding(get: { Color(hex: settings[keyPath: key]) }, set: { settings[keyPath: key] = $0.hexString })
    }
}

/// Verkleinerte Momentaufnahme des Querformat-Monitors mit Beispieldaten.
private struct MonitorPreview: View {
    let background: Color
    let text: Color

    private let rows: [(line: String, mot: Int, dir: String, time: String, tone: Int)] = [
        ("10", 4, "Dornach Bahnhof", "🚌💨", 2),
        ("11", 4, "Aesch", "3", 1),
        ("S3", 0, "Olten", "8", 0),
        ("49", 4, "Bachgraben", "14", 0),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Basel SBB").font(.system(size: 14, weight: .semibold))
                Spacer()
                Text("12:01").font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(text.opacity(0.6))
            }
            .padding(.horizontal, 16).frame(height: 34)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                Rectangle().fill(text.opacity(0.14)).frame(height: 0.5)
                HStack(spacing: 10) {
                    LineBadge(line: r.line, style: LineStyle.style(number: r.line, motType: r.mot), minWidth: 34)
                        .dynamicTypeSize(...DynamicTypeSize.large)
                    Text(r.dir).font(.system(size: 15, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(r.time).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                        if r.time != "🚌💨" { Text("min").font(.system(size: 11, weight: .medium)).foregroundStyle(text.opacity(0.6)) }
                    }
                    .foregroundStyle(r.tone == 2 ? .red : r.tone == 1 ? .orange : text)
                }
                .padding(.horizontal, 16).frame(maxHeight: .infinity)
            }
        }
        .foregroundStyle(text)
        .frame(height: 190)
        .background(background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(PWA.separator.opacity(0.5), lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Vorschau des Abfahrtsmonitors"))
    }
}

private struct HomeStopCard: View {
    @Environment(SettingsStore.self) private var settings
    var body: some View {
        SettingsCard("Heimhaltestelle", footer: "Wird als Startpunkt für die Reiseplanung verwendet. Wenn du eine Reise planst, wird diese Haltestelle automatisch als Abfahrtsort vorgeschlagen.") {
            if let home = settings.homeStop {
                HStack(spacing: 12) {
                    Image(systemName: "house").font(.system(size: 17)).foregroundStyle(PWA.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(home.stopName).font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label).lineLimit(1)
                        Text("Heimhaltestelle").font(.system(size: 13.6)).foregroundStyle(PWA.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("Entfernen") { settings.setHomeStop(nil) }
                        .font(.system(size: 15.2, weight: .medium)).foregroundStyle(.red).frame(minHeight: 44)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
            } else {
                StopSearchView(placeholder: "Heimhaltestelle suchen…", onSelect: { r in
                    settings.setHomeStop(Stop(stopId: r.id, stopName: r.name, lat: r.lat, lon: r.lon))
                }, maxResults: 5)
            }
        }
    }
}

private struct AssistantSettingsPage: View {
    var body: some View {
        SettingsPage(title: "ÖV-Assistent") { AssistantSettingsCard() }
    }
}

/// Zeile mit gleich breiten Textoptionen, aktive blau (Intervall / max. Abfahrten).
private struct ChoiceRow: View {
    let options: [Int]
    @Binding var selection: Int
    let label: (Int) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element) { i, o in
                if i > 0 { Rectangle().fill(PWA.separator.opacity(0.4)).frame(width: 0.5, height: 24) }
                Button { selection = o } label: {
                    Text(label(o)).font(.system(size: 15.2, weight: .medium))
                        .foregroundStyle(selection == o ? PWA.blue : PWA.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityAddTraits(selection == o ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 4)
    }
}

/// Konfigurierte Haltestelle: Name, Filter-Chips, ausklappbare Linienauswahl (PWA „Linien auswählen“).
struct StopConfigCard: View {
    let stopID: String
    /// Monitor-Haltestelle statt einer Abfahrten-Haltestelle (eigene Filter, ohne Pin).
    var monitor = false
    var client: EFAClient = .live

    @Environment(SettingsStore.self) private var settings
    @State private var open = false
    @State private var lines: [LineDirection] = []
    @State private var loading = false
    @State private var error: String?

    private var stop: Stop? { monitor ? settings.monitorStop : settings.stops.first { $0.id == stopID } }

    private func toggle(_ line: String, _ direction: String) {
        guard monitor else { settings.toggleFilter(stopID: stopID, line: line, direction: direction); return }
        if let i = settings.monitorStop?.filters.firstIndex(where: { $0.line == line && $0.direction == direction }) {
            settings.monitorStop?.filters.remove(at: i)
        } else {
            settings.monitorStop?.filters.append(StopFilter(line: line, direction: direction))
        }
    }

    private func clearFilters(_ stop: Stop) {
        if monitor { settings.monitorStop?.filters = [] }
        else { for f in stop.filters { settings.removeFilter(stopID: stop.id, filterID: f.id) } }
    }

    var body: some View {
        if let stop {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stop.stopName).font(.system(size: 15.2, weight: .semibold)).foregroundStyle(PWA.label).lineLimit(1)
                        Text(stop.filters.isEmpty ? "Alle Linien" : stop.filters.count == 1 ? "1 Linie ausgewählt" : "\(stop.filters.count) Linien ausgewählt")
                            .font(.system(size: 13.6)).foregroundStyle(PWA.secondary)
                    }
                    Spacer(minLength: 8)
                    if monitor {
                        Button("Nächstgelegene") { settings.monitorStop = nil }
                            .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.blue).frame(minHeight: 44)
                    } else {
                        Button { settings.togglePinned(id: stop.id) } label: {
                            Image(systemName: stop.pinned ? "pin.fill" : "pin").foregroundStyle(PWA.blue).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(Text(stop.pinned ? "Nicht mehr oben anpinnen" : "Oben anpinnen"))
                        Button("Entfernen") { settings.removeStop(id: stop.id) }
                            .font(.system(size: 15.2, weight: .medium)).foregroundStyle(.red).frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)

                if !stop.filters.isEmpty && !open {
                    FlowLayout(spacing: 6) {
                        ForEach(stop.filters) { f in
                            HStack(spacing: 4) {
                                Text(f.line.isEmpty ? "?" : f.line).font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(LineStyle.style(number: f.line, motType: 0).textColor)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(LineStyle.style(number: f.line, motType: 0).backgroundColor,
                                                in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                Text(f.direction).font(.system(size: 13.6)).foregroundStyle(PWA.label).lineLimit(1)
                            }
                            .padding(.leading, 6).padding(.trailing, 8).padding(.vertical, 4)
                            .background(PWA.muted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.bottom, 12)
                }

                Divider().overlay(PWA.separator.opacity(0.4))
                Button {
                    open.toggle()
                    if open && lines.isEmpty { Task { await load(stop) } }
                } label: {
                    HStack {
                        Text(open ? "Auswahl schliessen" : "Linien auswählen")
                            .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.blue)
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(PWA.secondary)
                            .rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(Text(open ? "Ausgeklappt" : "Eingeklappt"))

                if open { panel(stop) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .pwaCard()
        }
    }

    @ViewBuilder private func panel(_ stop: Stop) -> some View {
        Divider().overlay(PWA.separator.opacity(0.4))
        if loading {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Linien werden geladen…") }
                .font(.system(size: 14)).foregroundStyle(PWA.secondary).padding(20)
        } else if let error {
            Text(error).font(.system(size: 14)).foregroundStyle(.red).padding(16)
        } else if lines.isEmpty {
            Text("Keine Linien gefunden").font(.system(size: 14)).foregroundStyle(PWA.secondary).padding(16)
        } else {
            HStack {
                Text("Ohne Auswahl werden alle angezeigt").font(.system(size: 13.6)).foregroundStyle(PWA.secondary)
                Spacer()
                if !stop.filters.isEmpty {
                    Button("Alle abwählen") { clearFilters(stop) }
                    .font(.system(size: 13.6, weight: .medium)).foregroundStyle(.red).frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 2)
            ForEach(lines) { entry in
                let selected = stop.filters.contains { $0.line == entry.line && $0.direction == entry.direction }
                Divider().overlay(PWA.separator.opacity(0.25))
                Button { toggle(entry.line, entry.direction) } label: {
                    HStack(spacing: 12) {
                        LineBadge(line: entry.line.isEmpty ? "?" : entry.line,
                                  style: LineStyle.style(number: entry.line, motType: entry.motType), minWidth: 40)
                            .dynamicTypeSize(...DynamicTypeSize.large)
                        Text(entry.direction).font(.system(size: 15.2)).foregroundStyle(PWA.label).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ZStack {
                            Circle().strokeBorder(selected ? .clear : PWA.separator, lineWidth: 2).background(Circle().fill(selected ? PWA.blue : .clear))
                            if selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white) }
                        }
                        .frame(width: 24, height: 24)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func load(_ stop: Stop) async {
        loading = true; error = nil
        do { lines = try await client.getAvailableLines(stopId: stop.stopId) }
        catch { self.error = String(localized: "Linien konnten nicht geladen werden") }
        loading = false
    }
}

/// Einstellungen „ÖV-Assistent“: Status, was er kann, was er weiss, optionaler OpenRouter-Zugang, Verlauf.
struct AssistantSettingsCard: View {
    @Environment(AssistantStore.self) private var store
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    var client: OpenRouterClient = .live

    @State private var key = ""
    @State private var reveal = false
    @State private var models: [ModelInfo] = []
    @State private var loading = false
    @State private var error: String?
    @State private var confirmClear = false
    @State private var confirmRemove = false
    @FocusState private var keyFocused: Bool

    private var options: [ModelInfo] {
        store.model.isEmpty || models.contains { $0.id == store.model } ? models : [ModelInfo(id: store.model, name: store.model)] + models
    }
    private var hasKey: Bool { !store.apiKey.isEmpty }
    private var onDevice: Bool { AssistantAgent.onDeviceAvailable }

    var body: some View {
        statusCard
        abilitiesCard
        contextCard
        openRouterCard
        historyCard
    }

    // MARK: Status

    private var statusCard: some View {
        let (symbol, tint, title, detail): (String, Color, String, String) = {
            if store.isConfigured {
                return ("cloud.fill", .blue, String(localized: "OpenRouter"),
                        String(localized: "Deine Fragen gehen an OpenRouter und das Modell «\(store.model)». Das ist leistungsfähiger als das Gerätemodell."))
            }
            if onDevice {
                return ("sparkles", .purple, String(localized: "Apple Intelligence"),
                        String(localized: "Läuft direkt auf diesem iPhone. Kein Konto, kein Key, deine Fragen verlassen das Gerät nicht. Das Modell ist klein – bei schwierigen Fragen hilft OpenRouter weiter unten."))
            }
            return ("exclamationmark.triangle.fill", .orange, String(localized: "Nicht eingerichtet"),
                    String(localized: "Auf diesem Gerät ist Apple Intelligence nicht verfügbar. Richte unten einen OpenRouter-Zugang ein, um den Assistenten zu nutzen."))
        }()
        return SettingsCard("Wer antwortet?") {
            HStack(alignment: .top, spacing: 12) {
                IconTile(symbol, tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(PWA.label)
                    Text(detail).font(.system(size: 14)).foregroundStyle(PWA.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
        }
    }

    // MARK: Fähigkeiten

    private var abilitiesCard: some View {
        SettingsCard("Das kann er", footer: "Häufige Fragen wie Abfahrten, Störungen und der Heimweg beantwortet der Assistent direkt, ohne Sprachmodell – schnell und zuverlässig. Alles andere übernimmt das Modell.") {
            ForEach(Array(examples.enumerated()), id: \.offset) { i, ex in
                if i > 0 { Divider().overlay(PWA.separator.opacity(0.4)).padding(.leading, 56) }
                HStack(spacing: 12) {
                    IconTile(ex.0, ex.1)
                    Text(ex.2).font(.system(size: 15)).foregroundStyle(PWA.label)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16).frame(minHeight: 48)
            }
        }
    }

    private var examples: [(String, Color, String)] {[
        ("location.fill", .blue, String(localized: "«Abfahrten bei mir in der Nähe»")),
        ("house.fill", .green, String(localized: "«Wie komme ich nach Hause?»")),
        ("arrow.triangle.turn.up.right.diamond.fill", .orange, String(localized: "«Von Basel SBB zum Badischen Bahnhof um 18 Uhr»")),
        ("exclamationmark.triangle.fill", .red, String(localized: "«Gibt es Störungen?»")),
    ]}

    // MARK: Kontext

    private var contextCard: some View {
        SettingsCard("Was er über dich weiss", footer: store.shareContext
            ? "So versteht der Assistent «hier», «nach Hause» und deine Haltestellen. Mit OpenRouter werden diese Angaben als Text an den Anbieter gesendet – deine genauen Koordinaten nie, nur der Name der nächsten Haltestelle."
            : "Der Assistent kennt weder deinen Standort noch deine Haltestellen. «Hier» und «nach Hause» funktionieren dann nicht automatisch.") {
            Toggle("Standort und Haltestellen nutzen", isOn: Binding(get: { store.shareContext }, set: { store.setShareContext($0) }))
                .font(.system(size: 16, weight: .medium)).foregroundStyle(PWA.label)
                .padding(.horizontal, 16).frame(minHeight: 52)
            if store.shareContext {
                Divider().overlay(PWA.separator.opacity(0.4)).padding(.leading, 16)
                knowRow("location.fill", String(localized: "Standort"),
                        location.status == .ok ? String(localized: "Aktiv") : location.status == .denied ? String(localized: "Nicht erlaubt") : String(localized: "Wird ermittelt…"),
                        warn: location.status == .denied)
                Divider().overlay(PWA.separator.opacity(0.4)).padding(.leading, 16)
                knowRow("house.fill", String(localized: "Zuhause"), settings.homeStop?.stopName ?? String(localized: "Nicht gesetzt"), warn: settings.homeStop == nil)
                Divider().overlay(PWA.separator.opacity(0.4)).padding(.leading, 16)
                knowRow("star.fill", String(localized: "Gespeicherte Haltestellen"), settings.stops.isEmpty ? String(localized: "Keine") : "\(settings.stops.count)", warn: false)
            }
        }
    }

    private func knowRow(_ symbol: String, _ title: String, _ value: String, warn: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(PWA.secondary).frame(width: 20)
            Text(title).font(.system(size: 15)).foregroundStyle(PWA.label)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 15)).foregroundStyle(warn ? .orange : PWA.secondary).lineLimit(1)
        }
        .padding(.horizontal, 16).frame(minHeight: 44)
    }

    // MARK: OpenRouter

    private var openRouterCard: some View {
        SettingsCard("Eigenes Modell (optional)", footer: "OpenRouter (openrouter.ai) ist ein Dienst, der viele Sprachmodelle bündelt. Du brauchst dort ein Konto mit Guthaben und erstellst einen API Key. Die Nutzung kostet Geld nach Verbrauch. Der Key liegt im Schlüsselbund dieses iPhones und wird nicht über iCloud synchronisiert. Es werden nur Modelle mit Tool-Unterstützung angezeigt.") {
            if hasKey {
                HStack(spacing: 10) {
                    Image(systemName: "key.fill").foregroundStyle(.green)
                    Text("Key gespeichert").font(.system(size: 16, weight: .medium)).foregroundStyle(PWA.label)
                    Text("…" + String(store.apiKey.suffix(4))).font(.system(size: 14).monospaced()).foregroundStyle(PWA.secondary)
                    Spacer()
                    Button("Entfernen", role: .destructive) { confirmRemove = true }
                        .font(.system(size: 15, weight: .medium)).frame(minHeight: 44)
                }
                .padding(.horizontal, 16)
                Divider().overlay(PWA.separator.opacity(0.4))
                modelSection
            } else {
                keyEntry
            }
        }
        .alert("API Key entfernen?", isPresented: $confirmRemove) {
            Button("Abbrechen", role: .cancel) {}
            Button("Entfernen", role: .destructive) { removeKey() }
        } message: {
            Text("Key und gewähltes Modell werden von diesem Gerät gelöscht. Der Assistent nutzt danach wieder Apple Intelligence, falls verfügbar.")
        }
        .onAppear { if hasKey && models.isEmpty { Task { await loadModels() } } }
    }

    private var keyEntry: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Group {
                    if reveal { TextField("sk-or-…", text: $key) } else { SecureField("sk-or-…", text: $key) }
                }
                .font(.system(size: 16)).focused($keyFocused).submitLabel(.done).onSubmit(saveKey)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button { reveal.toggle() } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(PWA.secondary).frame(width: 44, height: 44)
                }
                .padding(.vertical, -8).padding(.trailing, -8)
                .accessibilityLabel(Text(reveal ? "API Key verbergen" : "API Key anzeigen"))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(PWA.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button(action: saveKey) {
                Text("Key speichern").font(.system(size: 16, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Link(destination: URL(string: "https://openrouter.ai/keys")!) {
                Label("Key bei OpenRouter erstellen", systemImage: "arrow.up.right.square").font(.system(size: 14))
            }
        }
        .padding(16)
    }

    @ViewBuilder private var modelSection: some View {
        Text("Modell").font(.system(size: 13.6, weight: .medium)).tracking(0.5).textCase(.uppercase)
            .foregroundStyle(PWA.secondary).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
        Group {
            if loading {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Modelle werden geladen…") }
                    .foregroundStyle(PWA.secondary).frame(minHeight: 44)
            } else if !options.isEmpty {
                Picker("Modell", selection: Binding(get: { store.model }, set: { store.setModel($0) })) {
                    if store.model.isEmpty { Text("Modell wählen…").tag("") }
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
                .labelsHidden().pickerStyle(.menu).tint(PWA.label)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(PWA.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                HStack {
                    Text("Kein Modell ausgewählt").foregroundStyle(PWA.secondary)
                    Spacer()
                    Button("Laden") { Task { await loadModels() } }.foregroundStyle(PWA.blue).fontWeight(.medium).frame(minHeight: 44)
                }
            }
        }
        .font(.system(size: 14.4)).padding(.horizontal, 12).padding(.bottom, 12)
        if let error { Text(error).font(.system(size: 14)).foregroundStyle(.red).padding(.horizontal, 16).padding(.bottom, 12) }
        if store.model.isEmpty && !loading && error == nil {
            Text("Wähle ein Modell, damit der Assistent OpenRouter nutzt.").font(.system(size: 13.6)).foregroundStyle(.orange)
                .padding(.horizontal, 16).padding(.bottom, 12)
        }
    }

    // MARK: Verlauf

    private var historyCard: some View {
        SettingsCard(footer: "Der Chatverlauf (letzte 10 Nachrichten) bleibt nur auf diesem iPhone.") {
            Button { confirmClear = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "trash").font(.system(size: 16)).foregroundStyle(.red)
                    Text("Chatverlauf löschen").font(.system(size: 15.2, weight: .medium)).foregroundStyle(.red)
                    Spacer()
                    if !store.history.isEmpty {
                        Text("\(store.history.count) Nachrichten").font(.system(size: 13.6)).foregroundStyle(PWA.secondary)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(store.history.isEmpty).opacity(store.history.isEmpty ? 0.4 : 1)
        }
        .alert("Chatverlauf löschen?", isPresented: $confirmClear) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) { store.clearHistory() }
        }
    }

    // MARK: Aktionen

    private func saveKey() {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { return }
        keyFocused = false; key = ""; error = nil
        store.setApiKey(k)
        Task { await loadModels() }
    }

    private func removeKey() {
        store.setApiKey("")    // setzt auch das Modell zurück
        models = []; error = nil; key = ""
    }

    private func loadModels() async {
        loading = true; error = nil
        defer { loading = false }
        do {
            models = try await client.fetchToolCapableModels(apiKey: store.apiKey)
            if store.model.isEmpty, let first = models.first { store.setModel(first.id) }
        } catch { self.error = String(localized: "Modelle konnten nicht geladen werden – API Key prüfen") }
    }
}

#Preview {
    SettingsView()
        .environment(SettingsStore(persistence: .init(suiteName: "preview-settings")))
        .environment(AssistantStore(defaults: UserDefaults(suiteName: "preview-settings")!))
}

/// Einfacher Umbruch-Container für Chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 300, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(bounds.width, subviews)
        for (i, f) in r.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: .unspecified)
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            frames.append(CGRect(x: x, y: y, width: sz.width, height: sz.height))
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxW = max(maxW, x - spacing)
        }
        return (CGSize(width: maxW, height: y + rowH), frames)
    }
}
