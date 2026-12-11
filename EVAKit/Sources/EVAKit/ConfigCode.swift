import Foundation

/// QR-/URL-Export-Format, kompatibel zur PWA (`SettingsView.vue`):
/// `base64(utf8(JSON))` von `[{ i, n, la?, lo?, f?: [[line, direction], …] }]`,
/// als URL `https://ov.b65.ch/?import=<base64>`.
public enum ConfigCode {
    public static let webOrigin = "https://ov.b65.ch"
    public static let urlScheme = "ch.b65.ov"

    public enum DecodeError: Error, Equatable { case invalid }

    public static func encode(_ stops: [Stop]) -> String {
        let compact: [[String: Any]] = stops.map { stop in
            var e: [String: Any] = ["i": stop.stopId, "n": stop.stopName]
            if let lat = stop.lat { e["la"] = lat }
            if let lon = stop.lon { e["lo"] = lon }
            if !stop.filters.isEmpty { e["f"] = stop.filters.map { [$0.line, $0.direction] } }
            return e
        }
        let json = (try? JSONSerialization.data(withJSONObject: compact, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("[]".utf8)
        return json.base64EncodedString()
    }

    /// Web-URL, die auch die PWA öffnet (und per QR-Code scanbar ist).
    public static func exportURL(_ stops: [Stop]) -> String { "\(webOrigin)/?import=\(encode(stops))" }

    /// Akzeptiert Export-URL (Web oder `ch.b65.ov://…?import=`) oder den reinen Base64-Code.
    /// Liefert neue Stops (frische IDs), Duplikate nach `stopId` entfernt (wie `addStop`).
    public static func decode(_ input: String) throws -> [Stop] {
        var code = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = code.range(of: "?import=") {
            code = String(code[r.upperBound...]).components(separatedBy: "&")[0]
        }
        if code.contains("%") { code = code.removingPercentEncoding ?? code }
        // "+" kann durch URL-Parser zu " " werden; URL-sichere Variante tolerieren.
        code = code.replacingOccurrences(of: " ", with: "+")
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }

        guard let raw = Data(base64Encoded: code),
              let list = try? JSONSerialization.jsonObject(with: raw) as? [Any] else { throw DecodeError.invalid }

        var stops: [Stop] = []
        for case let s as [String: Any] in list {
            guard let id = (s["i"] ?? s["stopId"]) as? String,
                  let name = (s["n"] ?? s["stopName"]) as? String,
                  !stops.contains(where: { $0.stopId == id }) else { continue }
            var filters: [StopFilter] = []
            for f in (s["f"] ?? s["filters"]) as? [Any] ?? [] {
                if let pair = f as? [Any] {
                    filters.append(StopFilter(line: (pair.first as? String ?? "").trimmingCharacters(in: .whitespaces),
                                              direction: (pair.dropFirst().first as? String ?? "").trimmingCharacters(in: .whitespaces)))
                } else if let o = f as? [String: Any] {
                    filters.append(StopFilter(line: (o["line"] as? String ?? "").trimmingCharacters(in: .whitespaces),
                                              direction: (o["direction"] as? String ?? "").trimmingCharacters(in: .whitespaces)))
                }
            }
            stops.append(Stop(stopId: id, stopName: name,
                              lat: (s["la"] as? NSNumber)?.doubleValue, lon: (s["lo"] as? NSNumber)?.doubleValue,
                              filters: filters))
        }
        return stops
    }
}
