import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Design-Tokens der PWA (tailwind.config.js) – gleiche Farben, Radien, Schatten.
public enum PWA {
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        #if canImport(UIKit) && !os(watchOS)
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
        #else
        Color(hex: String(light, radix: 16))
        #endif
    }

    public static let blue = Color(hex: "0A84FF")
    public static let background = dyn(0xF2F2F7, 0x121214)
    public static let card = dyn(0xFFFFFF, 0x242426)
    public static let elevated = dyn(0xF9FAFB, 0x2F2F33)        // gray-50 / ios-dark-elevated
    public static let muted = dyn(0xF3F4F6, 0x2F2F33)           // gray-100 (sekundäre Pille)
    public static let separator = dyn(0xC6C6C8, 0x3C3C3F)
    public static let label = dyn(0x1C1C1E, 0xFFFFFF)
    // Hell: #636366 (Kontrast 5,9:1 auf Weiss, WCAG AA); dunkel: iOS-Grau.
    public static let secondary = dyn(0x636366, 0x8E8E93)
    public static let skeleton = dyn(0xE5E7EB, 0x3C3C3F)        // gray-200
}

/// Schrift in fester Grundgrösse, die mit der Dynamic-Type-Einstellung des Systems mitwächst.
private struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    init(size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight; self.design = design
    }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: weight, design: design)) }
}

public extension View {
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}

/// `withAnimation`, das «Bewegung reduzieren» respektiert.
public func withMotion<T>(_ animation: Animation = .spring(duration: 0.4), _ body: () throws -> T) rethrows -> T {
    #if canImport(UIKit) && !os(watchOS)
    try withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : animation, body)
    #else
    try withAnimation(animation, body)
    #endif
}

private struct SidebarLayoutKey: EnvironmentKey { static let defaultValue = false }

public extension View {
    /// Zentrierte, lesbare Spalte (nur im iPad-Layout begrenzt).
    func readableColumn(_ width: CGFloat = 640) -> some View { modifier(ReadableColumn(width: width)) }
}

private struct ReadableColumn: ViewModifier {
    let width: CGFloat
    @Environment(\.sidebarLayout) private var sidebar
    func body(content: Content) -> some View {
        content.frame(maxWidth: sidebar ? width : .infinity).frame(maxWidth: .infinity)
    }
}

public extension EnvironmentValues {
    /// iPad mit Sidebar (breite Size Class): keine schwebende Tab-Bar, grössere Ränder.
    var sidebarLayout: Bool {
        get { self[SidebarLayoutKey.self] }
        set { self[SidebarLayoutKey.self] = newValue }
    }
}

#if canImport(UIKit) && !os(watchOS)
extension UIColor {
    convenience init(hex v: UInt32) {
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
#endif

public extension View {
    /// Glaskarte (Liquid Glass ab iOS/watchOS 26, sonst Material), optional mit Farbverlauf aus `tint`
    /// (z. B. den Linienfarben einer Haltestelle). Ohne Tönung: neutrales Glas.
    func pwaCard(radius: CGFloat = 16, tint: [Color] = []) -> some View {
        modifier(GlassCard(radius: radius, tint: tint))
    }

    /// Seitenhintergrund: weicher, farbiger Verlauf statt flachem Grau.
    func pwaPage() -> some View {
        background { PageBackground().ignoresSafeArea() }
            .tint(PWA.blue)
    }
}

struct GlassCard: ViewModifier {
    let radius: CGFloat
    let tint: [Color]
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let wash = LinearGradient(colors: tint.isEmpty ? [.clear] : tint.map { $0.opacity(scheme == .dark ? 0.14 : 0.08) },
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        if reduceTransparency {
            content.background { shape.fill(PWA.card); shape.fill(wash) }
        } else if #available(iOS 26, watchOS 26, macOS 26, *) {
            content
                .background { shape.fill(wash) }
                .glassEffect(.regular, in: shape)
        } else {
            content.background { shape.fill(.regularMaterial); shape.fill(wash) }
                .overlay { shape.strokeBorder(.white.opacity(scheme == .dark ? 0.08 : 0.5), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
        }
    }
}

struct PageBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            PWA.background
            LinearGradient(colors: [PWA.blue.opacity(scheme == .dark ? 0.12 : 0.06), .clear], startPoint: .top, endPoint: .center)
        }
    }
}

/// Grosser Seitentitel (text-3xl font-bold tracking-tight) mit optionalem Trailing-Element.
public struct PageHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    let trailing: Trailing

    public init(_ title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title; self.trailing = trailing()
    }

    public var body: some View {
        HStack {
            Text(title).scaledFont(30, weight: .bold).tracking(-0.4)
                .foregroundStyle(PWA.label).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.top, 12)
    }
}

/// Abschnittstitel über einer Karte (text-xs semibold uppercase tracking-wide).
public struct SectionLabel: View {
    let text: LocalizedStringKey
    public init(_ text: LocalizedStringKey) { self.text = text }
    public var body: some View {
        Text(text).scaledFont(13.6, weight: .semibold).tracking(0.5).textCase(.uppercase)
            .foregroundStyle(PWA.secondary).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Weisse Einstellungs-Karte mit optionalem Titel (Kopfzeile + Trennlinie) und Fusszeile.
public struct SettingsCard<Content: View>: View {
    let title: LocalizedStringKey?
    let footer: LocalizedStringKey?
    let content: Content
    public init(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.footer = footer; self.content = content()
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title).scaledFont(13.6, weight: .medium).tracking(0.5).textCase(.uppercase)
                    .foregroundStyle(PWA.secondary).padding(.horizontal, 16).padding(.vertical, 12)
                Divider().overlay(PWA.separator.opacity(0.4))
            }
            content
            if let footer {
                Text(footer).scaledFont(13.6).foregroundStyle(PWA.secondary)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .pwaCard()
    }
}
