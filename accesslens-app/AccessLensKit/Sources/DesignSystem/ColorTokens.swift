import SwiftUI
import UIKit

/// sRGB colour stored as 0xRRGGBB. Single source of truth for token values (04 §6–7), shared by
/// the runtime `Color`s and the contrast unit tests.
public struct RGBHex: Hashable, Sendable {
    public let value: UInt32
    public init(_ value: UInt32) { self.value = value }

    public var red: Double { Double((value >> 16) & 0xFF) / 255 }
    public var green: Double { Double((value >> 8) & 0xFF) / 255 }
    public var blue: Double { Double(value & 0xFF) / 255 }

    /// WCAG 2.x relative luminance.
    public var relativeLuminance: Double {
        func channel(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    /// WCAG 2.x contrast ratio between two colours (1…21).
    public static func contrastRatio(_ a: RGBHex, _ b: RGBHex) -> Double {
        let (l1, l2) = (a.relativeLuminance, b.relativeLuminance)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: 1) }
}

/// Design tokens from docs 04 §7.1 (base palette) and §6 (status colours), light and dark.
/// Increased-contrast variants are scheduled for Phase 06 after review (04 §7.1).
public enum ColorToken: String, CaseIterable, Sendable {
    case canvas, surface, ink, inkSecondary, brand, onBrand, accent, border
    case statusMeets, statusGaps, statusCannotConfirm, statusConflicting, statusBarrier, statusNoData

    public var light: RGBHex {
        switch self {
        case .canvas: RGBHex(0xF7F9F5)
        case .surface: RGBHex(0xFFFFFF)
        case .ink: RGBHex(0x141C18)
        case .inkSecondary: RGBHex(0x5F6B66)
        case .brand: RGBHex(0x123D32)
        case .onBrand: RGBHex(0xFFFFFF)
        case .accent: RGBHex(0xC7F36B)
        case .border: RGBHex(0x6B7872)
        case .statusMeets: RGBHex(0x1B6B45)
        case .statusGaps: RGBHex(0x8A5300)
        case .statusCannotConfirm: RGBHex(0x4A5852)
        case .statusConflicting: RGBHex(0x5E3A9E)
        case .statusBarrier: RGBHex(0xB3261E)
        case .statusNoData: RGBHex(0x4A5852)
        }
    }

    public var dark: RGBHex {
        switch self {
        case .canvas: RGBHex(0x141C18)
        case .surface: RGBHex(0x1E2A24)
        case .ink: RGBHex(0xF7F9F5)
        case .inkSecondary: RGBHex(0xA9B6B0)
        case .brand: RGBHex(0xC7F36B)
        case .onBrand: RGBHex(0x123D32)
        case .accent: RGBHex(0xC7F36B)
        case .border: RGBHex(0x6E8178)
        case .statusMeets: RGBHex(0x7ED9A6)
        case .statusGaps: RGBHex(0xF2B84B)
        case .statusCannotConfirm: RGBHex(0xB5C2BC)
        case .statusConflicting: RGBHex(0xC9B3F5)
        case .statusBarrier: RGBHex(0xFF8A80)
        case .statusNoData: RGBHex(0xB5C2BC)
        }
    }

    /// Dynamic colour that follows the trait collection's light/dark appearance.
    public var color: Color {
        let (light, dark) = (light.uiColor, dark.uiColor)
        return Color(uiColor: UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
    }
}

extension Color {
    /// AccessLens design tokens, e.g. `.foregroundStyle(Color.al.ink)`.
    public enum al {
        public static var canvas: Color { ColorToken.canvas.color }
        public static var surface: Color { ColorToken.surface.color }
        public static var ink: Color { ColorToken.ink.color }
        public static var inkSecondary: Color { ColorToken.inkSecondary.color }
        public static var brand: Color { ColorToken.brand.color }
        public static var onBrand: Color { ColorToken.onBrand.color }
        /// Never use as text on light surfaces (04 §7.1).
        public static var accent: Color { ColorToken.accent.color }
        public static var border: Color { ColorToken.border.color }
        /// Text on an `accent` (lime) fill in both appearances: forest on lime, 9.46:1 (04 §7.1).
        public static var onAccent: Color { Color(uiColor: ColorToken.brand.light.uiColor) }
    }
}
