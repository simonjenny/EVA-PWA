import EVAKit
import SwiftUI

extension Color {
    /// "#RRGGBB"
    public init(hex: String) {
        let h = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let v = UInt32(h, radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension LineStyle {
    public var backgroundColor: Color { Color(hex: background) }
    public var textColor: Color { Color(hex: text) }
}
