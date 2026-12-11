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
    public static let secondary = Color(hex: "8E8E93")
    public static let skeleton = dyn(0xE5E7EB, 0x3C3C3F)        // gray-200
}

#if canImport(UIKit) && !os(watchOS)
extension UIColor {
    convenience init(hex v: UInt32) {
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
#endif

public extension View {
    /// Weisse Karte (dunkel #242426), rounded-2xl, shadow-card.
    func pwaCard(radius: CGFloat = 16) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(PWA.card)
                .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
        }
    }

    /// Seitenhintergrund der PWA (#F2F2F7 / #121214).
    func pwaPage() -> some View {
        background(PWA.background.ignoresSafeArea())
            .tint(PWA.blue)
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
            Text(title).font(.system(size: 30, weight: .bold)).tracking(-0.4)
                .foregroundStyle(PWA.label).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.top, 12)
    }
}

public extension View {
    /// Listen-/Formularseite im PWA-Look: grosser Titel statt Navigationsleiste, PWA-Hintergrund.
    func pwaScreen(_ title: LocalizedStringKey) -> some View {
        scrollContentBackground(.hidden)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title).padding(.horizontal, 16).padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PWA.background)
            }
            .pwaPage()
    }
}

/// Abschnittstitel über einer Karte (text-xs semibold uppercase tracking-wide).
public struct SectionLabel: View {
    let text: LocalizedStringKey
    public init(_ text: LocalizedStringKey) { self.text = text }
    public var body: some View {
        Text(text).font(.system(size: 13.6, weight: .semibold)).tracking(0.5).textCase(.uppercase)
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
                Text(title).font(.system(size: 13.6, weight: .medium)).tracking(0.5).textCase(.uppercase)
                    .foregroundStyle(PWA.secondary).padding(.horizontal, 16).padding(.vertical, 12)
                Divider().overlay(PWA.separator.opacity(0.4))
            }
            content
            if let footer {
                Text(footer).font(.system(size: 13.6)).foregroundStyle(PWA.secondary)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .pwaCard()
    }
}
