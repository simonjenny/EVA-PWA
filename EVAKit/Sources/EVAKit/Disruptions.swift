import Foundation

/// Störungsmeldung der BVB (Port von `getDisruptions()` in efa.js).
public struct Disruption: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var description: String
    public var cause: String
    public var validFrom: String?
    public var validTo: String?
    public var affectedLines: [String]
    public var affectedStops: [String]
}

/// Aufbereitung von Störungstexten (kann HTML enthalten).
public enum DisruptionText {
    /// Tags entfernen, Entities auflösen, in Absätze teilen.
    public static func paragraphs(_ raw: String) -> [String] {
        blocks(raw).map { String($0.characters) }
    }

    /// Wie `paragraphs`, aber mit Fett aus <strong>/<b>. Zeilenumbrüche im Quelltext zählen nicht,
    /// nur <br>/<div>/<p>; leere Zeilen trennen Absätze, einfache Umbrüche bleiben im Absatz.
    public static func blocks(_ raw: String) -> [AttributedString] {
        var t = raw.replacingOccurrences(of: "\\s*[\\r\\n]+\\s*", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "<br ?/?>|</p>|</li>|</div>|</h[1-6]>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<(strong|b)( [^>]*)?>", with: "\u{1}", options: .regularExpression)
        t = t.replacingOccurrences(of: "</(strong|b)>", with: "\u{2}", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        // &amp; zuletzt, sonst entstehen Doppel-Entities
        let named = ["nbsp": " ", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "auml": "ä", "ouml": "ö", "uuml": "ü", "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß",
                     "eacute": "é", "egrave": "è", "agrave": "à", "ndash": "–", "mdash": "—", "hellip": "…", "laquo": "«", "raquo": "»", "amp": "&"]
        for (k, v) in named { t = t.replacingOccurrences(of: "&\(k);", with: v) }
        // numerische Entities (&#228; / &#xE4;)
        while let r = t.range(of: "&#x?[0-9A-Fa-f]+;", options: .regularExpression) {
            let body = t[r].dropFirst(2).dropLast()
            let code = body.hasPrefix("x") || body.hasPrefix("X") ? UInt32(body.dropFirst(), radix: 16) : UInt32(body)
            t.replaceSubrange(r, with: code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? "")
        }
        // Zeilen bereinigen, leere Zeilen trennen Absätze
        var paras: [[String]] = [[]]
        for line in t.components(separatedBy: "\n") {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.replacingOccurrences(of: "[\u{1}\u{2} ]", with: "", options: .regularExpression).isEmpty { if !paras[paras.count - 1].isEmpty { paras.append([]) } }
            else { paras[paras.count - 1].append(l) }
        }
        return paras.filter { !$0.isEmpty }.map { lines in
            var out = AttributedString(), bold = false
            for ch in lines.joined(separator: "\n") {
                if ch == "\u{1}" { bold = true } else if ch == "\u{2}" { bold = false }
                else { var c = AttributedString(String(ch)); if bold { c.inlinePresentationIntent = .stronglyEmphasized }; out += c }
            }
            return out
        }
    }
}

extension Disruption {
    /// «Bis 5. Mai, 04:00» bzw. «Ab …», sonst nil.
    public var validityText: String? {
        func parse(_ s: String?) -> Date? {
            guard let s, !s.isEmpty else { return nil }
            if let d = ISO8601DateFormatter().date(from: s) { return d }
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = EFA.timeZone
            for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"] { f.dateFormat = fmt; if let d = f.date(from: s) { return d } }
            return nil
        }
        let out = DateFormatter(); out.locale = Locale.current; out.timeZone = EFA.timeZone
        out.dateFormat = "d. MMM, HH:mm"
        if let to = parse(validTo) { return String(localized: "Bis \(out.string(from: to))") }
        if let from = parse(validFrom) { return String(localized: "Ab \(out.string(from: from))") }
        return nil
    }

    /// Betrifft die Meldung diese Haltestelle (nach Name) oder eine der gezeigten Linien?
    public func affects(stopName: String, lines: Set<String>) -> Bool {
        let name = stopName.lowercased()
        let byStop = affectedStops.contains { s in
            let t = s.lowercased()
            return !t.isEmpty && (name.contains(t) || t.contains(name))
        }
        return byStop || affectedLines.contains { lines.contains($0) }
    }
}

struct DisruptionEnvelope: Decodable {
    var items: [Disruption]

    enum K: String, CodingKey { case infos }
    enum InfoK: String, CodingKey { case current }

    init(from decoder: Decoder) throws {
        let infos = try? decoder.container(keyedBy: K.self).nestedContainer(keyedBy: InfoK.self, forKey: .infos)
        items = infos?.lenientArray(Raw.self, .current).map(\.value) ?? []
    }

    struct Raw: Decodable {
        var value: Disruption
        enum K: String, CodingKey { case id, urlText, content, properties, timestamps, affected }
        struct Props: Decodable { var additionalContent: String?; var genericParams: [String: JSONValue]? }
        struct Stamps: Decodable {
            var validity: [Span]
            struct Span: Decodable { var from: String?; var to: String? }
            enum K: String, CodingKey { case validity }
            init(from d: Decoder) throws { validity = try d.container(keyedBy: K.self).lenientArray(Span.self, .validity) }
        }
        struct Affected: Decodable {
            var lines: [Line]; var stops: [StopRef]
            enum K: String, CodingKey { case lines, stops }
            init(from d: Decoder) throws {
                let c = try d.container(keyedBy: K.self)
                lines = c.lenientArray(Line.self, .lines); stops = c.lenientArray(StopRef.self, .stops)
            }
        }
        struct Line: Decodable { var number: String?; var name: String? }
        struct StopRef: Decodable { var name: String? }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            let props = try? c.decodeIfPresent(Props.self, forKey: .properties)
            let span = (try? c.decodeIfPresent(Stamps.self, forKey: .timestamps))?.validity.first
            let aff = try? c.decodeIfPresent(Affected.self, forKey: .affected)
            let lines = aff?.lines ?? [], stops = aff?.stops ?? []
            value = Disruption(
                id: c.lenientString(.id) ?? UUID().uuidString,
                title: c.lenientString(.urlText) ?? "",
                // content ist der volle Text; additionalContent nur eine Kurzfassung
                description: firstNonEmpty(c.lenientString(.content), props?.additionalContent),
                cause: props?.genericParams?["AlertCause"]?.string ?? "",
                validFrom: span?.from, validTo: span?.to,
                affectedLines: lines.compactMap { firstNonEmpty($0.number, $0.name).nilIfEmpty }.unique(),
                affectedStops: stops.compactMap { $0.name?.nilIfEmpty }.unique())
        }
    }
}

private extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

/// Doppelte entfernen, Reihenfolge behalten (EFA liefert Linien je Richtung mehrfach).
private extension Array where Element: Hashable {
    func unique() -> [Element] { var seen = Set<Element>(); return filter { seen.insert($0).inserted } }
}

extension EFAClient {
    public static let disruptionsURL = URL(string: "https://ems.ivi.bvb.ch/addinfo/nvbw/bvb_homepage_device")!

    /// Aktuelle Störungen und Baustellen im BVB-Netz.
    public func getDisruptions() async throws -> [Disruption] {
        try await fetch(DisruptionEnvelope.self, Self.disruptionsURL).items
    }
}
