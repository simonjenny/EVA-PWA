import EVAKit
import EVAUI
import SwiftUI

/// ÖV-Assistent (Port von AssistantView.vue): Chat mit Tool-Aufrufen via OpenRouter.
struct AssistantView: View {
    var openSettings: () -> Void

    @Environment(AssistantStore.self) private var store
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location

    @State private var input = ""
    @State private var loading = false
    @State private var error: String?
    @State private var canRetry = false
    @State private var confirmClear = false
    @FocusState private var focused: Bool

    /// Immer dieselben Vorschläge, unabhängig von Standort-Status und Einstellungen (gleiche Startseite nach jedem Löschen).
    private let suggestions: [(icon: String, label: String, prompt: String)] = [
        ("location.fill", String(localized: "Abfahrten bei mir in der Nähe"), String(localized: "Abfahrten bei mir in der Nähe")),
        ("house.fill", String(localized: "Wie komme ich nach Hause?"), String(localized: "Wie komme ich nach Hause?")),
        ("exclamationmark.triangle.fill", String(localized: "Aktuelle Störungen"), String(localized: "Aktuelle Störungen")),
        // Angezeigt «EuroAirport», gesendet mit der genauen Haltestelle.
        ("airplane", String(localized: "Wie komme ich vom Bahnhof SBB zum EuroAirport?"),
         String(localized: "Wie komme ich vom Bahnhof SBB zu Basel EuroAirport, Abflug?")),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if ready { chat } else { missingKey }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader("ÖV-Assistent") {
                    if !store.history.isEmpty {
                        Button { confirmClear = true } label: {
                            Image(systemName: "square.and.pencil").scaledFont(20).foregroundStyle(PWA.blue).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(Text("Neuer Chat"))
                    }
                }.padding(.horizontal, 20).padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .readableColumn(720)
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("Neuen Chat beginnen?", isPresented: $confirmClear) {
                Button("Abbrechen", role: .cancel) {}
                Button("Verlauf löschen", role: .destructive) { store.clearHistory(); error = nil }
            } message: { Text("Der bisherige Verlauf wird gelöscht.") }
            .pwaPage()
            .navigationDestination(for: Trip.self) { TripDetailView(trip: $0) }
        }
    }

    /// Mit Key: OpenRouter. Ohne Key: Apples Modell auf dem Gerät, falls verfügbar (Test).
    private var ready: Bool { store.isConfigured || AssistantAgent.onDeviceAvailable }

    private var missingKey: some View {
        ContentUnavailableView {
            Label("Assistent nicht eingerichtet", systemImage: "sparkles")
        } description: {
            Text("Dieses Gerät kann den Assistenten nicht selbst ausführen (Apple Intelligence fehlt oder ist aus). Du kannst stattdessen einen eigenen OpenRouter-Zugang einrichten.")
        } actions: {
            Button("Assistent einrichten", action: openSettings).buttonStyle(.borderedProminent)
        }
    }

    private var chat: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if store.history.isEmpty { emptyState }
                    ForEach(Array(store.history.enumerated()), id: \.offset) { i, msg in
                        MessageView(message: msg) { input = $0; Task { await send() } }.id(i)
                    }
                    if loading {
                        TypingIndicator().id("typing")
                    }
                    if let error {
                        ErrorBox(error, retry: canRetry ? { Task { await run() } } : nil).id("error")
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .readableColumn(720)
            }
            .scrollDismissesKeyboard(.immediately)
            .simultaneousGesture(TapGesture().onEnded { focused = false })
            .onChange(of: store.history.count) { scrollDown(proxy) }
            .onChange(of: loading) { scrollDown(proxy) }
            .onChange(of: error) { scrollDown(proxy) }
            .onAppear { location.start(); scrollDown(proxy) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if focused && input.isEmpty && !loading && !store.history.isEmpty { suggestionRow }
                inputBar
            }
            .readableColumn(720)
        }
    }

    private func scrollDown(_ proxy: ScrollViewProxy) {
        withMotion(.default) {
            if error != nil { proxy.scrollTo("error", anchor: .bottom) }
            else if loading { proxy.scrollTo("typing", anchor: .bottom) }
            else if !store.history.isEmpty { proxy.scrollTo(store.history.count - 1, anchor: .bottom) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 28) {
            VStack(spacing: 10) {
                Image(systemName: "sparkles").scaledFont(30, weight: .regular).foregroundStyle(PWA.blue)
                    .accessibilityHidden(true)
                Text("Wie kann ich helfen?").font(.title2.weight(.semibold))
                Text("Abfahrten, Verbindungen und Störungen – auch mit «hier» und «nach Hause».")
                    .font(.subheadline).foregroundStyle(PWA.secondary).multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            VStack(spacing: 0) {
                ForEach(Array(suggestions.enumerated()), id: \.element.label) { i, s in
                    if i > 0 { Divider().padding(.leading, 52) }
                    Button { input = s.prompt; Task { await send() } } label: {
                        HStack(spacing: 14) {
                            Image(systemName: s.icon).scaledFont(15, weight: .medium).foregroundStyle(PWA.blue)
                                .frame(width: 24)
                            Text(s.label).font(.body).foregroundStyle(PWA.label).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right").scaledFont(12, weight: .semibold)
                                .foregroundStyle(PWA.secondary.opacity(0.7))
                        }
                        .padding(.horizontal, 16).padding(.vertical, 13).frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .pwaCard(radius: 20)
            Text(contextLine).font(.footnote).foregroundStyle(PWA.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 4).padding(.top, 48)
    }

    /// Feste Zeile, damit die Startseite immer gleich aussieht.
    private var contextLine: String {
        store.shareContext ? String(localized: "Tipp: Mit Standort und Heimhaltestelle versteht er «hier» und «nach Hause».")
                           : String(localized: "Standort und Haltestellen werden nicht an den Assistenten weitergegeben.")
    }

    /// Vorschläge über dem Eingabefeld, solange nichts getippt ist.
    private var suggestionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(suggestions, id: \.label) { s in
                    Button { input = s.prompt; Task { await send() } } label: {
                        Text(s.label).font(.subheadline).foregroundStyle(PWA.label)
                            .padding(.horizontal, 14).frame(height: 36)
                    }
                    .buttonStyle(.plain)
                    .pwaCard(radius: 18)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 4)
        }
    }

    private var canSend: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !loading }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Nachricht", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .font(.body)
                .padding(.leading, 16).padding(.vertical, 11)
                .accessibilityLabel(Text("Nachricht"))
            if !input.isEmpty {
                Button { input = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 32, height: 32)
                }
                .padding(.bottom, 6)
                .accessibilityLabel(Text("Eingabe löschen"))
            }
            Button { Task { await send() } } label: {
                Image(systemName: "arrow.up").scaledFont(15, weight: .bold).foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(canSend ? PWA.blue : Color.secondary.opacity(0.35), in: Circle())
            }
            .padding(.trailing, 6).padding(.bottom, 6)
            .disabled(!canSend)
            .accessibilityLabel(Text("Senden"))
        }
        .pwaCard(radius: 22)
        .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 8)
    }

    private func send() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !loading, ready else { return }
        input = ""; error = nil; focused = false
        store.addMessage(ChatMessage(role: "user", content: text))
        await run()
    }

    /// Kontext frisch aufbauen; die nächste Haltestelle wird vorab bestimmt, damit «hier» ohne Tool-Aufruf klappt.
    private func makeContext(efa: EFAClient) async -> AssistantContext {
        guard store.shareContext else { return AssistantContext() }
        let coord = location.coordinate
        var nearest: StopResult?
        if let coord { nearest = try? await efa.findNearestStop(lat: coord.lat, lon: coord.lon) }
        return AssistantContext(home: settings.homeStop, monitor: settings.monitorStop, favorites: settings.stops,
                                routes: settings.savedRoutes, location: coord, nearest: nearest)
    }

    private func run() async {
        loading = true; error = nil
        defer { loading = false }
        let loc = location
        let agent = AssistantAgent(location: {
            guard let c = await MainActor.run(body: { loc.coordinate }) else {
                throw AssistantError(String(localized: "Standort konnte nicht ermittelt werden – Zugriff verweigert"))
            }
            return c
        })
        do {
            let context = await makeContext(efa: agent.efa)
            let lastUser = store.history.last(where: { $0.role == "user" })?.content ?? ""
            let reply: ChatMessage?
            if let quick = await agent.runSkill(for: lastUser, context: context) {
                reply = quick
            } else if store.isConfigured {
                reply = try await agent.respond(history: store.history, apiKey: store.apiKey, model: store.model, context: context)
            } else {
                reply = try await agent.respondOnDevice(history: store.history, context: context)
            }
            if let reply { store.addMessage(reply) }
            canRetry = false
        } catch {
            canRetry = true
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct MessageView: View {
    let message: ChatMessage
    var choose: (String) -> Void = { _ in }

    private var hasCards: Bool {
        !(message.trips ?? []).isEmpty || !(message.departures ?? []).isEmpty || !(message.disruptions ?? []).isEmpty
    }

    /// Mit Karten: nur die einleitenden Zeilen, keine Aufzählung, die die Karte wiederholt.
    private var shownText: String {
        guard hasCards else { return message.content }
        var out: [String] = []
        for line in message.content.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("- ") || t.hasPrefix("• ") || t.hasPrefix("* ") || t.first?.isNumber == true { break }
            out.append(line)
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        if message.role == "user" {
            Text(message.content)
                .font(.body)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(PWA.blue, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 56)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if !shownText.isEmpty {
                    MarkdownView(text: shownText)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color(.systemGray5), in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 6, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous))
                }
                if let choices = message.choices, !choices.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(choices, id: \.self) { o in
                            Button { choose(o.reply) } label: {
                                Text(o.label).font(.subheadline.weight(.medium)).foregroundStyle(PWA.blue)
                                    .frame(maxWidth: .infinity).padding(.horizontal, 14).frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                            .pwaCard(radius: 16)
                        }
                    }
                }
                ForEach(message.disruptions ?? []) { DisruptionCard(disruption: $0) }
                if let deps = message.departures, !deps.isEmpty { DeparturesCard(departures: deps) }
                ForEach(Array((message.trips ?? []).enumerated()), id: \.offset) { _, ct in
                    if let trip = ct.trip { TripCard(trip: trip) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 32)
        }
    }
}

private struct DisruptionCard: View {
    let disruption: Disruption
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).padding(.top, 2)
                    Text(disruption.title).font(.subheadline.weight(.semibold)).foregroundStyle(PWA.label)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(PWA.secondary).padding(.top, 3)
                }
                if !disruption.affectedLines.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(disruption.affectedLines, id: \.self) {
                            LineBadge(line: $0, style: LineStyle.style(for: ServingLine(number: $0, motType: 4)), minWidth: 36)
                        }
                    }
                }
                if let v = disruption.validityText {
                    Text(v).font(.footnote).foregroundStyle(PWA.secondary)
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pwaCard(radius: 20)
        .sheet(isPresented: $open) { DisruptionSheet(disruption: disruption) }
    }
}

private struct DeparturesCard: View {
    let departures: [ChatDeparture]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(departures.enumerated()), id: \.offset) { i, d in
                if i > 0 { Divider().padding(.leading, 16) }
                HStack(spacing: 12) {
                    LineBadge(d.serving)
                    Text(d.direction).scaledFont(14).foregroundStyle(PWA.secondary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if d.cancelled {
                        Text("Fällt aus").scaledFont(13, weight: .bold).foregroundStyle(.red)
                    } else {
                        if let delay = d.delay, delay > 0 {
                            Text("+\(delay)").scaledFont(12, weight: .semibold).monospacedDigit().foregroundStyle(.orange)
                        }
                        CountdownPill(minutes: d.minutes)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
        .pwaCard(radius: 20)
    }
}

private struct TripCard: View {
    let trip: Trip

    var body: some View {
        if let s = TripSummary(trip) {
            NavigationLink(value: trip) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(s.origin).lineLimit(1)
                            Image(systemName: "arrow.right").imageScale(.small)
                            Text(s.destination).lineLimit(1)
                        }
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(s.depTime).scaledFont(16, weight: .semibold).monospacedDigit()
                            Image(systemName: "arrow.right").imageScale(.small).foregroundStyle(.secondary)
                            Text(s.arrTime).scaledFont(16, weight: .semibold).monospacedDigit()
                            Text(s.duration).font(.caption).foregroundStyle(.secondary)
                            if s.changes > 0 { Text("· \(s.changes)×").font(.caption).foregroundStyle(.secondary) }
                        }
                        HStack(spacing: 4) {
                            ForEach(Array(s.lines.enumerated()), id: \.offset) { _, leg in
                                LineBadge(line: leg.number, style: leg.style, minWidth: 28)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .pwaCard()
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct TypingIndicator: View {
    @State private var phase = false
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Circle().frame(width: 8, height: 8).foregroundStyle(.secondary)
                    .opacity(phase ? 1 : 0.3)
                    .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.15), value: phase)
            }
        }
        .padding(.vertical, 6)
        .onAppear { phase = true }
        .accessibilityElement().accessibilityLabel(Text("Assistent antwortet"))
    }
}

/// Block-Markdown (Überschriften, Listen, Tabellen) mit Inline-Formatierung.
struct MarkdownView: View {
    let text: String

    private func inline(_ s: String) -> Text {
        let a = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        return Text(a ?? AttributedString(s))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(MarkdownBlock.parse(text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let t): inline(t).bold().padding(.top, 4)
                case .paragraph(let t): inline(t)
                case .spacer: Color.clear.frame(height: 4)
                case .rule: Divider().padding(.vertical, 4)
                case .bullet(let marker, let t):
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Text(marker); inline(t) }
                case .table(let header, let rows):
                    ScrollView(.horizontal, showsIndicators: false) {
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                            GridRow { ForEach(Array(header.enumerated()), id: \.offset) { _, h in inline(h).bold() } }
                            Divider()
                            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                                GridRow { ForEach(Array(r.enumerated()), id: \.offset) { _, c in inline(c) } }
                            }
                        }
                        .font(.footnote).padding(8)
                    }
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.vertical, 4)
                }
            }
        }
        .font(.body)
        .textSelection(.enabled)
    }
}
