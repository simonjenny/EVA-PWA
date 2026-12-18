import EVAKit
import EVAUI
import SwiftUI

/// Verbindungsdetails (Port von TripDetailView.vue): Teilstrecken-Timeline, Störungen, Teilen.
struct TripDetailView: View {
    let trip: Trip
    var origin: StopResult?
    var destination: StopResult?
    var date: Date = Date()
    /// iPad: neben der Liste statt gepusht, ohne eigenen Hintergrund und ohne Kopfzeile (steht links in der Liste).
    var embedded = false
    @Environment(\.openURL) private var openURL
    @Environment(SettingsStore.self) private var settings

    /// ponytail: Schema `ch.blt.tickets` stammt aus der Info.plist der App; Start/Ziel-Parameter sind nicht öffentlich dokumentiert.
    private func openTicketsApp() {
        openURL(URL(string: "ch.blt.tickets://")!) { accepted in
            if !accepted { openURL(URL(string: "https://apps.apple.com/app/id906674404")!) }
        }
    }

    private func fareRow(_ f: TNWFare.Estimate) -> some View {
        let me = TNWFare.personal(f, settings.fareProfile)
        let free = me.price == 0
        let base = settings.fareProfile.age == .child || settings.fareProfile.hasHalbtax ? f.reduced : f.adult
        func chf(_ v: Double) -> String { String(format: "%.2f", v) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if free {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green).scaledFont(26)
                    Text("Gratis").scaledFont(34, weight: .bold, design: .rounded).foregroundStyle(.green)
                    Text("CHF \(chf(base))").font(.system(size: 15).monospacedDigit()).strikethrough()
                        .foregroundStyle(PWA.secondary)
                } else {
                    Text("CHF").scaledFont(15, weight: .semibold).foregroundStyle(PWA.secondary)
                    Text(chf(me.price)).font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(PWA.label)
                }
                Spacer(minLength: 0)
            }
            // Zonen-Leiste: gefüllt = befahrene Zonen (Kurzstrecke = Halbbalken).
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(1...8, id: \.self) { i in
                        Capsule().fill(i <= f.zones ? PWA.blue.opacity(f.isShortRoute ? 0.45 : 1) : PWA.separator.opacity(0.35))
                            .frame(height: 6)
                    }
                }
                HStack {
                    Text(f.isShortRoute ? "Kurzstrecke" : "\(f.zones) \(f.zones == 1 ? "Zone" : "Zonen")")
                    Spacer()
                    Label("\(f.validity) gültig", systemImage: "clock")
                }
                .scaledFont(13, weight: .medium).foregroundStyle(PWA.secondary)
            }
            ForEach(me.notes, id: \.self) { n in
                Label(n, systemImage: "info.circle").scaledFont(13).foregroundStyle(PWA.secondary)
                    .labelStyle(.titleAndIcon)
            }
            Text("Schätzung · Einzelbillett 2. Klasse · Tarif ab \(TNWFare.tariffDate)").scaledFont(11).foregroundStyle(PWA.secondary.opacity(0.8))
        }
        .padding(16)
        .pwaCard(radius: 20).padding(.horizontal, 20).padding(.top, 12)
        .accessibilityElement(children: .combine)
    }

    private var fare: TNWFare.Estimate? { TNWFare.estimate(trip) }

    /// Preis und Billett nur, wenn aktiviert und die Fahrt etwas kostet (kein Abo deckt sie ab).
    private var showFare: Bool {
        let p = settings.fareProfile
        guard p.showPricing else { return false }
        if let fare { return TNWFare.personal(fare, p).price > 0 }
        return !(p.hasGA || p.hasUAbo)
    }

    var body: some View {
        Group {
            if embedded { scrollBody } else { sheetBody }
        }
        .modifier(PageIfStandalone(standalone: !embedded))
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .primaryAction) { TripActions(trip: trip, origin: origin, destination: destination, date: date) }
            }
        }
    }

    /// Alles unter der Kopfzeile: Etappen, Preis, Billett.
    private var details: some View {
        VStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(trip.legs.enumerated()), id: \.offset) { i, leg in
                        LegTimeline(leg: leg, prev: i > 0 ? trip.legs[i - 1] : nil,
                                    next: i + 1 < trip.legs.count ? trip.legs[i + 1] : nil)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 20)
                .pwaCard(radius: 24)
                .padding(.horizontal, 20)
                if showFare, let fare { fareRow(fare) }
                else if settings.fareProfile.showPricing, let fare,
                        let note = TNWFare.personal(fare, settings.fareProfile).notes.first {
                    Label(note, systemImage: "checkmark.seal.fill").scaledFont(14, weight: .medium).foregroundStyle(.green)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 12)
                }
                if showFare {
                    Button(action: openTicketsApp) {
                        Label("Billett in der TNW-Tickets-App", systemImage: "ticket")
                            .scaledFont(16, weight: .semibold).foregroundStyle(PWA.blue)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .pwaCard(radius: 16)
                    }
                    .padding(.horizontal, 20).padding(.top, 12)
                }
                Color.clear.frame(height: 110)
        }
    }

    /// iPad: Liste neben der Karte.
    private var scrollBody: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 16)
                details
            }
        }
    }

    // MARK: iPhone – Karte als Hintergrund, Details als ziehbares Sheet (klein / mittel / gross)

    private enum Detent: CaseIterable { case small, medium, large }
    @State private var detent: Detent = .medium
    @GestureState private var drag: CGFloat = 0

    private func height(_ d: Detent, _ full: CGFloat) -> CGFloat {
        switch d { case .small: 200; case .medium: full * 0.7; case .large: full * 0.92 }
    }

    private var sheetBody: some View {
        GeometryReader { geo in
            let full = geo.size.height
            let live = min(max(height(detent, full) - drag, height(.small, full)), height(.large, full))
            ZStack(alignment: .bottom) {
                TripRouteMap(trip: trip)
                    .safeAreaPadding(.bottom, height(.medium, full))
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Capsule().fill(PWA.secondary.opacity(0.4)).frame(width: 36, height: 5).padding(.top, 8).padding(.bottom, 10)
                        headerText.padding(.horizontal, 20).padding(.bottom, 14)
                    }
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global) // global: sonst bewegt sich der Griff mit dem Sheet und die Geste zittert
                        .updating($drag) { v, state, _ in state = v.translation.height }
                        .onEnded { v in
                            let target = height(detent, full) - v.predictedEndTranslation.height
                            withMotion(.spring(duration: 0.35)) {
                                detent = Detent.allCases.min { abs(height($0, full) - target) < abs(height($1, full) - target) } ?? detent
                            }
                        })
                    .accessibilityAdjustableAction { dir in
                        withMotion(.spring(duration: 0.35)) {
                            switch (dir, detent) {
                            case (.increment, .small): detent = .medium
                            case (.increment, .medium): detent = .large
                            case (.decrement, .large): detent = .medium
                            case (.decrement, .medium): detent = .small
                            default: break
                            }
                        }
                    }
                    ScrollView { details }
                        .scrollDisabled(detent == .small)
                }
                .frame(height: live, alignment: .top)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous))
                .overlay(alignment: .top) { UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous).stroke(PWA.separator.opacity(0.35), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.18), radius: 16, y: -2)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var header: some View { headerText.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 16) }

    private var headerText: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(trip.departure?.dateTime?.label ?? "–")
                Image(systemName: "arrow.right").scaledFont(20, weight: .semibold).foregroundStyle(PWA.secondary)
                Text(trip.arrival?.dateTime?.label ?? "–")
            }
            .scaledFont(34, weight: .bold).monospacedDigit().foregroundStyle(PWA.label)
            .accessibilityAddTraits(.isHeader)
            Text("\(trip.durationLabel ?? "–") · \(trip.changes == 0 ? String(localized: "Direkt") : trip.changes == 1 ? String(localized: "1 Umstieg") : String(localized: "\(trip.changes) Umstiege"))")
                .scaledFont(15).foregroundStyle(PWA.secondary)
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

/// Timeline wie PWA: [Zeit 48] [Punkt+Linie 24] [Inhalt].
private struct LegTimeline: View {
    let leg: TripLeg
    let prev: TripLeg?
    let next: TripLeg?
    @State private var showStops = false
    @State private var shownDisruption: Int?

    private var color: Color { leg.style.backgroundColor }

    var body: some View {
        if leg.isWalk { walk } else { transit }
    }

    private var walk: some View {
        HStack(alignment: .center, spacing: 0) {
            Color.clear.frame(width: 48)
            DashedLine().frame(width: 24)
            HStack(spacing: 8) {
                Image(systemName: "figure.walk")
                Text(leg.timeMinute.map { "Fussweg \($0) Min." } ?? "Fussweg").scaledFont(14)
            }
            .foregroundStyle(PWA.secondary).padding(.leading, 12).padding(.vertical, 12)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }

    private var transit: some View {
        VStack(spacing: 0) {
            row(time: shown(leg.departure), late: late(leg.departure), dim: prev.map { !$0.isWalk } ?? false, top: .dot, bottom: .line) {
                if prev == nil || prev!.isWalk {
                    stopName(leg.departure)
                } else {
                    Text("Abfahrt").scaledFont(14).foregroundStyle(PWA.secondary)
                }
            }
            row(time: nil, top: .line, bottom: .line) { info.padding(.vertical, 8) }
            if showStops {
                ForEach(Array(leg.intermediateStops.enumerated()), id: \.offset) { _, s in
                    row(time: s.dateTime?.label, small: true, top: .line, bottom: .ring) {
                        Text(s.name).scaledFont(14).foregroundStyle(PWA.secondary).padding(.vertical, 2)
                    }
                }
            }
            row(time: shown(leg.arrival), late: late(leg.arrival), top: .line, bottom: next == nil ? .none : .separator) {
                VStack(alignment: .leading, spacing: 4) {
                    stopName(leg.arrival)
                    if let n = next, !n.isWalk {
                        Text("Umstieg · Abfahrt \(n.departure?.dateTime?.label ?? "–")")
                            .scaledFont(12).foregroundStyle(PWA.secondary)
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(leg.line.isEmpty ? leg.modeLabel : leg.line).scaledFont(13, weight: .bold)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(leg.style.backgroundColor, in: RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(leg.style.textColor)
                Text(leg.modeLabel).scaledFont(14, weight: .semibold).foregroundStyle(PWA.label)
                if !leg.destination.isEmpty {
                    Text("→ \(leg.destination)").scaledFont(13).foregroundStyle(PWA.secondary)
                }
            }
            ForEach(Array(leg.disruptions.enumerated()), id: \.offset) { i, d in
                Button { shownDisruption = i } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle").scaledFont(13).foregroundStyle(.yellow)
                        Text(d.title).scaledFont(13, weight: .semibold).multilineTextAlignment(.leading)
                            .foregroundStyle(Color.yellow.opacity(0.9))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").scaledFont(10).foregroundStyle(.yellow)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10).frame(minHeight: 44)
                    .background(Color.yellow.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Zeigt die Details der Störung"))
            }
            if !leg.intermediateStops.isEmpty {
                Button { withMotion(.default) { showStops.toggle() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.down").scaledFont(11).rotationEffect(.degrees(showStops ? 180 : 0))
                        Text(showStops ? "Ausblenden" : "\(leg.intermediateStops.count) Zwischenstationen")
                    }
                    .scaledFont(13).foregroundStyle(PWA.secondary).frame(minHeight: 44)
                }
            }
        }
        .sheet(isPresented: Binding(get: { shownDisruption != nil }, set: { if !$0 { shownDisruption = nil } })) {
            if let i = shownDisruption, leg.disruptions.indices.contains(i) {
                DisruptionSheet(title: leg.disruptions[i].title, text: leg.disruptions[i].text)
            }
        }
    }

    private func stopName(_ p: TripPoint?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(p?.name ?? "").scaledFont(16, weight: .semibold).foregroundStyle(PWA.label)
            if let pl = p?.platform, !pl.isEmpty {
                Text("Gleis/Steig \(pl)").scaledFont(12).foregroundStyle(PWA.secondary)
            }
        }
    }

    enum Mark { case dot, line, ring, separator, none }

    /// Echtzeit, falls vorhanden, sonst Sollzeit.
    private func shown(_ p: TripPoint?) -> String { p?.dateTime.map { $0.rtTime ?? $0.label } ?? "–" }
    private func late(_ p: TripPoint?) -> Bool { (p?.dateTime?.delayMinutes ?? 0) > 0 }

    private func row<C: View>(time: String?, late: Bool = false, dim: Bool = false, small: Bool = false, top: Mark, bottom: Mark,
                              @ViewBuilder content: () -> C) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(time ?? "").font(.system(size: small ? 12 : 15, weight: small ? .regular : .bold)).monospacedDigit()
                .foregroundStyle(late ? .orange : dim || small ? PWA.secondary : PWA.label)
                .frame(width: 48, alignment: .trailing).padding(.trailing, 12).padding(.top, small ? 2 : 0)
            Rail(color: color, top: top, bottom: bottom).frame(width: 24)
            content().padding(.leading, 12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }

    private struct Rail: View {
        let color: Color
        let top: Mark
        let bottom: Mark
        var body: some View {
            GeometryReader { g in
                let x = g.size.width / 2
                Path { p in
                    if top == .line || top == .ring { p.move(to: .init(x: x, y: 0)); p.addLine(to: .init(x: x, y: 10)) }
                    if bottom != .none { p.move(to: .init(x: x, y: 10)); p.addLine(to: .init(x: x, y: g.size.height)) }
                }
                .stroke(bottom == .separator ? PWA.separator : color, lineWidth: 1.5)
                if top == .dot || top == .line && bottom != .ring {
                    Circle().fill(color).frame(width: 12, height: 12).position(x: x, y: 10)
                        .opacity(top == .dot || bottom == .separator || bottom == .none ? 1 : 0)
                }
                if bottom == .ring { Circle().stroke(color, lineWidth: 2).background(Circle().fill(PWA.background)).frame(width: 8, height: 8).position(x: x, y: 10) }
            }
        }
    }
}

private struct DashedLine: View {
    var body: some View {
        GeometryReader { g in
            Path { p in p.move(to: .init(x: g.size.width / 2, y: 0)); p.addLine(to: .init(x: g.size.width / 2, y: g.size.height)) }
                .stroke(PWA.separator, style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
        }
    }
}

#Preview {
    NavigationStack {
        TripDetailView(trip: PreviewData.trip)
    }
}

enum PreviewData {
    static let trip: Trip = {
        let json = """
        {"duration":"00:08","legs":[{"mode":{"type":"4","number":"10","destination":"Dornach, Bahnhof"},"timeMinute":"1",
        "points":[{"name":"Aeschenplatz","usage":"departure","dateTime":{"date":"12.12.2026","time":"08:56"}},
                  {"name":"Bahnhof SBB","usage":"arrival","dateTime":{"date":"12.12.2026","time":"08:57"}}]},
        {"mode":{"type":"99"},"timeMinute":"7","points":[{"name":"Bahnhof SBB","usage":"departure","dateTime":{"date":"12.12.2026","time":"08:57"}},
                  {"name":"Basel SBB","usage":"arrival","dateTime":{"date":"12.12.2026","time":"09:04"}}]}]}
        """
        return try! JSONDecoder().decode(Trip.self, from: Data(json.utf8))
    }()
}

private struct PageIfStandalone: ViewModifier {
    let standalone: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if standalone { content.pwaPage() } else { content.tint(PWA.blue) }
    }
}

/// «Unterwegs» (Erinnerung, Live Activity) und «Teilen»: in der Navigationsleiste bzw. im Titel (iPad).
struct TripActions: View {
    let trip: Trip
    var origin: StopResult?
    var destination: StopResult?
    var date: Date = Date()
    @State private var reminderOn = false
    @State private var notice: String?

    var body: some View {
        // Grosse, getrennte Tippflächen: die Symbole lagen zu nah beieinander.
        HStack(spacing: 20) {
            reminderMenu.frame(width: 44, height: 44).contentShape(Rectangle())
            shareButton.frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal, 6)
        .sensoryFeedback(.success, trigger: reminderOn)
        .task(id: trip.id) { reminderOn = await TripReminders.isScheduled(trip) }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var reminderMenu: some View {
        Menu {
            if reminderOn || TripReminders.canRemind(trip) {
            Button {
                Task {
                    if reminderOn { TripReminders.cancel(trip); reminderOn = false }
                    else if await TripReminders.schedule(trip) { reminderOn = true }
                    else { notice = String(localized: "Erinnerung nicht möglich: Mitteilungen sind nicht erlaubt oder die Abfahrt ist zu nah.") }
                }
            } label: {
                Label(reminderOn ? "Erinnerung aus" : "5 Minuten vorher erinnern", systemImage: reminderOn ? "bell.slash" : "bell")
            }
            }
            Button {
                if !TripReminders.startLiveActivity(trip) {
                    notice = String(localized: "Live Activity nicht möglich: In den Einstellungen erlauben oder Abfahrtszeit fehlt.")
                }
            } label: { Label("Live Activity starten", systemImage: "platter.filled.top.iphone") }
        } label: { Label("Unterwegs", systemImage: "bell") }
    }

    private var shareButton: some View {
        ShareLink(item: trip.shareText(shareURL: shareURL), subject: Text("Reiseverbindung")) {
            Label("Teilen", systemImage: "square.and.arrow.up")
        }
    }

    /// Gleiche Query wie die PWA (`/trip/detail?from&to&date&dep`).
    private var shareURL: URL? {
        guard let o = origin, let d = destination else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = EFA.timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        var comps = URLComponents(string: "https://ov.b65.ch/trip/detail")
        comps?.queryItems = [
            .init(name: "from", value: o.id), .init(name: "to", value: d.id),
            .init(name: "date", value: String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)),
            .init(name: "dep", value: trip.departure?.dateTime?.time ?? ""),
        ]
        return comps?.url
    }
}
