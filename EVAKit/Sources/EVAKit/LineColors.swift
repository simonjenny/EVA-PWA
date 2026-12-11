import Foundation

/// Port von `src/utils/lineColors.js`. Farben als Hex, UI-neutral.
public struct LineStyle: Hashable, Sendable {
    public let background: String
    public let text: String

    static let white = "#FFFFFF", black = "#000000"

    static let bvb: [String: LineStyle] = {
        func s(_ bg: String, _ dark: Bool = false) -> LineStyle { .init(background: bg, text: dark ? black : white) }
        var m: [String: LineStyle] = [
            "1": s("#633000"), "2": s("#993300"), "3": s("#663399"), "6": s("#0000CC"), "8": s("#CC00FF"),
            "10": s("#FFFF00", true), "11": s("#FF0000"), "12": s("#800080"), "14": s("#FF6600"),
            "15": s("#006600"), "16": s("#00CC00"), "17": s("#0000FF"), "21": s("#99CCFF", true),
        ]
        for n in ["30", "31", "32", "33", "34", "35", "36", "38", "42", "45", "46", "48", "50"] { m[n] = s("#808080") }
        return m
    }()

    static let mot: [Int: LineStyle] = [
        0: .init(background: "#00963A", text: white),   // S-Bahn
        1: .init(background: "#1C5FAD", text: white),   // U-Bahn / Stadtbahn
        2: .init(background: "#E30613", text: white),   // Schnellbahn
        4: .init(background: "#D4511A", text: white),   // Tram / Stadtbahn
        5: .init(background: "#808080", text: black),   // Stadtbus
        6: .init(background: "#808080", text: black),   // Regionalbus
        7: .init(background: "#7C4DFF", text: white),   // Fernbus
        9: .init(background: "#00ACC1", text: white),   // Fähre
        13: .init(background: "#DB0A5B", text: white),  // Fernverkehr
        15: .init(background: "#00897B", text: white),  // Bergbahn
        16: .init(background: "#E53935", text: white),  // Fernzug
    ]

    public static let fallback = LineStyle(background: "#6366F1", text: white)

    public static func style(for line: ServingLine?) -> LineStyle {
        guard let line else { return fallback }
        return style(number: line.displayNumber, motType: line.motType)
    }

    /// Priorität: BVB/BLT-Nummer → Präfix (S/U/STR/T) → motType → Fallback.
    public static func style(number: String, motType: Int) -> LineStyle {
        if let s = bvb[number] { return s }
        let upper = number.uppercased()
        func digitAfter(_ prefix: String) -> Bool {
            guard upper.hasPrefix(prefix), let next = upper.dropFirst(prefix.count).first else { return false }
            return next.isASCII && next.isNumber
        }
        if digitAfter("S") { return .init(background: "#00963A", text: white) }
        if digitAfter("U") { return .init(background: "#1C5FAD", text: white) }
        if upper.hasPrefix("STR") || digitAfter("T") { return .init(background: "#E5001A", text: white) }
        return mot[motType] ?? fallback
    }
}
