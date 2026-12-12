import EVAKit
import EVAUI
import SwiftUI

/// Einstellungen (Port von SettingsView.vue): Abschnitte als weisse Karten.
struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.colorScheme) private var scheme
    @State private var showExport = false
    @State private var showImport = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader("Einstellungen").padding(.bottom, 12)

                    SectionLabel("Allgemein")
                    SettingsCard {
                        Toggle("Dark Mode", isOn: Binding(
                            get: { settings.appearance == .dark || (settings.appearance == .system && scheme == .dark) },
                            set: { settings.appearance = $0 ? .dark : .light }))
                            .font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                            .padding(.horizontal, 16).frame(minHeight: 56)
                    }
                    .padding(.bottom, 12)

                    SectionLabel("Reiseplaner")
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
                    .padding(.bottom, 12)

                    SectionLabel("Abfahrten")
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

                    SectionLabel("Daten").padding(.top, 12)
                    SettingsCard {
                        actionRow("qrcode", "QR-Code exportieren", "Auf einem anderen Gerät scannen oder URL kopieren") { showExport = true }
                        Divider().overlay(PWA.separator.opacity(0.4))
                        actionRow("square.and.arrow.down", "Einstellungen importieren", "Export-URL oder Code einfügen") { showImport = true }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 32)
            }
            .toolbar(.hidden, for: .navigationBar)
            .pwaPage()
            .sheet(isPresented: $showExport) { ExportSheet() }
            .sheet(isPresented: $showImport) { ImportSheet() }
        }
    }

    private func actionRow(_ symbol: String, _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(PWA.blue).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15.2, weight: .medium)).foregroundStyle(PWA.label)
                    Text(subtitle).font(.system(size: 13.6)).foregroundStyle(PWA.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 14).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
    var client: EFAClient = .live

    @Environment(SettingsStore.self) private var settings
    @State private var open = false
    @State private var lines: [LineDirection] = []
    @State private var loading = false
    @State private var error: String?

    private var stop: Stop? { settings.stops.first { $0.id == stopID } }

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
                    Button { settings.togglePinned(id: stop.id) } label: {
                        Image(systemName: stop.pinned ? "pin.fill" : "pin").foregroundStyle(PWA.blue).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text(stop.pinned ? "Nicht mehr oben anpinnen" : "Oben anpinnen"))
                    Button("Entfernen") { settings.removeStop(id: stop.id) }
                        .font(.system(size: 15.2, weight: .medium)).foregroundStyle(.red).frame(minHeight: 44)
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
                    Button("Alle abwählen") {
                        for f in stop.filters { settings.removeFilter(stopID: stop.id, filterID: f.id) }
                    }
                    .font(.system(size: 13.6, weight: .medium)).foregroundStyle(.red).frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 2)
            ForEach(lines) { entry in
                let selected = stop.filters.contains { $0.line == entry.line && $0.direction == entry.direction }
                Divider().overlay(PWA.separator.opacity(0.25))
                Button { settings.toggleFilter(stopID: stop.id, line: entry.line, direction: entry.direction) } label: {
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

#Preview {
    SettingsView()
        .environment(SettingsStore(persistence: .init(suiteName: "preview-settings")))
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
