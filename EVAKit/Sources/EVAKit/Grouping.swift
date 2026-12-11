import Foundation

/// Eine Zeile der Haltestellenkarte: erste Abfahrt + bis zu 2 Zeiten derselben Linie/Richtung.
public struct DepartureGroup: Hashable, Sendable, Identifiable {
    public var departure: Departure
    public var times: [Departure]
    public var id: String { departure.id + "#\(times.count)" }
}

/// Port von `groupedDepartures` / `isSameDirection` (StopCard.vue).
public enum DepartureGrouping {
    /// Zwei Richtungen gelten als gleich, wenn ihr erster Namensteil übereinstimmt.
    public static func isSameDirection(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return a == b }
        if a == b { return true }
        func seg(_ s: String) -> String {
            let first = s.split(separator: ",", omittingEmptySubsequences: false).first.map(String.init) ?? s
            let word = first.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
            return word.lowercased()
        }
        let s1 = seg(a), s2 = seg(b)
        return s1.count > 3 && s1 == s2
    }

    /// Pro Linie max. 2 Abfahrten, ähnliche Richtungen zusammengefasst. Linienreihenfolge = erstes Auftreten.
    public static func group(_ deps: [Departure]) -> [DepartureGroup] {
        var order: [String] = []
        var byLine: [String: [Departure]] = [:]
        for d in deps {
            let line = d.servingLine?.displayNumber.nonEmpty ?? "?"
            if byLine[line] == nil { order.append(line) }
            byLine[line, default: []].append(d)
        }
        var out: [DepartureGroup] = []
        for line in order {
            var subs: [DepartureGroup] = []
            for d in (byLine[line] ?? []).prefix(2) {
                let dir = d.servingLine?.direction ?? ""
                if let i = subs.firstIndex(where: { isSameDirection($0.departure.servingLine?.direction ?? "", dir) }) {
                    subs[i].times.append(d)
                } else {
                    subs.append(DepartureGroup(departure: d, times: [d]))
                }
            }
            out += subs
        }
        return out
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
