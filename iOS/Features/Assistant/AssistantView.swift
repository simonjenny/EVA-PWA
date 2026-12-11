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
    @FocusState private var focused: Bool

    private let suggestions = [String(localized: "Abfahrten ab meinem Standort"),
                               String(localized: "Wie komme ich nach Hause?"),
                               String(localized: "Aktuelle Störungen")]

    var body: some View {
        NavigationStack {
            Group {
                if store.isConfigured { chat } else { missingKey }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader("ÖV-Assistent").padding(.horizontal, 16).padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: .leading).background(PWA.background)
            }
            .toolbar(.hidden, for: .navigationBar)
            .pwaPage()
            .navigationDestination(for: Trip.self) { TripDetailView(trip: $0) }
        }
    }

    private var missingKey: some View {
        ContentUnavailableView {
            Label("API Key fehlt", systemImage: "key.slash")
        } description: {
            Text("Bitte OpenRouter API Key und Modell in den Einstellungen konfigurieren.")
        } actions: {
            Button("Zu den Einstellungen", action: openSettings).buttonStyle(.borderedProminent)
        }
    }

    private var chat: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if store.history.isEmpty { emptyState }
                    ForEach(Array(store.history.enumerated()), id: \.offset) { i, msg in
                        MessageView(message: msg).id(i)
                    }
                    if loading {
                        TypingIndicator().id("typing")
                    }
                    if let error {
                        ErrorBox(error, retry: canRetry ? { Task { await run() } } : nil).id("error")
                    }
                }
                .padding(.horizontal).padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.history.count) { scrollDown(proxy) }
            .onChange(of: loading) { scrollDown(proxy) }
            .onChange(of: error) { scrollDown(proxy) }
            .onAppear { location.start(); scrollDown(proxy) }
        }
        .safeAreaInset(edge: .bottom) { inputBar }
    }

    private func scrollDown(_ proxy: ScrollViewProxy) {
        withAnimation {
            if error != nil { proxy.scrollTo("error", anchor: .bottom) }
            else if loading { proxy.scrollTo("typing", anchor: .bottom) }
            else if !store.history.isEmpty { proxy.scrollTo(store.history.count - 1, anchor: .bottom) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.fill").font(.largeTitle).foregroundStyle(.tint)
            Text("Abfahrten, Verbindungen oder Störungen im BVB-Netz.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            FlowLayout(spacing: 8) {
                ForEach(suggestions, id: \.self) { s in
                    Button { input = s; Task { await send() } } label: {
                        Text(s).font(.system(size: 14)).foregroundStyle(PWA.blue)
                            .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 44).pwaCard(radius: 22)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 48)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Nachricht eingeben…", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(PWA.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .onSubmit { Task { await send() } }
                .accessibilityLabel(Text("Nachricht"))
            Button { Task { await send() } } label: {
                Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(PWA.blue, in: Circle())
            }
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || loading)
            .accessibilityLabel(Text("Senden"))
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(PWA.card)
    }

    private func send() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !loading, store.isConfigured else { return }
        input = ""; error = nil
        store.addMessage(ChatMessage(role: "user", content: text))
        await run()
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
            if let reply = try await agent.respond(history: store.history, apiKey: store.apiKey,
                                                   model: store.model, home: settings.homeStop) {
                store.addMessage(reply)
            }
            canRetry = false
        } catch {
            canRetry = true
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct MessageView: View {
    let message: ChatMessage

    var body: some View {
        if message.role == "user" {
            Text(message.content)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(PWA.blue, in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, bottomTrailingRadius: 6, topTrailingRadius: 16))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 56)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                MarkdownView(text: message.content)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PWA.card, in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 6, bottomTrailingRadius: 16, topTrailingRadius: 16))
                ForEach(Array((message.trips ?? []).enumerated()), id: \.offset) { _, ct in
                    if let trip = ct.trip { TripCard(trip: trip) }
                }
            }
            .padding(.trailing, 24)
        }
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
                            Text(s.depTime).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                            Image(systemName: "arrow.right").imageScale(.small).foregroundStyle(.secondary)
                            Text(s.arrTime).font(.system(size: 16, weight: .semibold)).monospacedDigit()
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
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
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
        .font(.subheadline)
        .textSelection(.enabled)
    }
}

/// Einfacher Umbruch-Container für die Vorschlags-Chips.
private struct FlowLayout: Layout {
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

#Preview {
    AssistantView(openSettings: {})
        .environment(AssistantStore(defaults: UserDefaults(suiteName: "preview-assistant")!, secret: SecretStore(load: { "k" }, save: { _ in })))
        .environment(SettingsStore(persistence: .init(suiteName: "preview-assistant")))
        .environment(LocationService())
}
