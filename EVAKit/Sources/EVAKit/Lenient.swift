import Foundation

/// Tolerante Dekodierung für EFA-JSON: Zahlen/Strings sind teils vertauscht,
/// bei genau einem Treffer kommt ein Objekt statt eines Arrays (`ensureArray` der PWA).
extension KeyedDecodingContainer {
    func lenientString(_ key: Key) -> String? {
        if let s = try? decodeIfPresent(String.self, forKey: key) { return s }
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return String(i) }
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return String(d) }
        return nil
    }

    func lenientInt(_ key: Key) -> Int? {
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return i }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            return Int(s.trimmingCharacters(in: .whitespaces))
        }
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return Int(d) }
        return nil
    }

    /// null / fehlend → [], Einzelobjekt → [x], Array → Array.
    func lenientArray<T: Decodable>(_ type: T.Type, _ key: Key) -> [T] {
        if let arr = try? decodeIfPresent([T].self, forKey: key) { return arr }
        if let one = try? decodeIfPresent(T.self, forKey: key) { return [one] }
        return []
    }
}

/// `"lon,lat"` (Reihenfolge beachten: lon zuerst!) → (lat, lon).
func parseLonLat(_ s: String?) -> (lat: Double, lon: Double)? {
    guard let s else { return nil }
    let parts = s.split(separator: ",", omittingEmptySubsequences: false)
    guard parts.count >= 2,
          let lon = Double(parts[0].trimmingCharacters(in: .whitespaces)),
          let lat = Double(parts[1].trimmingCharacters(in: .whitespaces)),
          lat != 0, lon != 0 else { return nil }
    return (lat, lon)
}

/// JS-Semantik `a || b`: leerer String zählt als "nicht vorhanden".
func firstNonEmpty(_ values: String?...) -> String {
    values.first { !($0 ?? "").isEmpty }.flatMap { $0 } ?? ""
}
