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

/// Design tokens. Redesign 2026-11 (docs/ui-redesign/03-design-system.md): warm off-white canvas, charcoal ink,
/// a deliberate lime signature and semantic status colours. Every value was contrast-checked (tests below and
/// 03 §2); the prompt's #73776F (unknown) and #DC2626 (barrier) were darkened to stay ≥ 4.5:1 on every surface.
/// Lime is a brand/selection colour only — never a "verified" or "safe" signal.
public enum ColorToken: String, CaseIterable, Sendable {
    case canvas, surface, ink, inkSecondary, brand, onBrand, accent, border
    case statusMeets, statusGaps, statusCannotConfirm, statusConflicting, statusBarrier, statusNoData
    /// Quiet grouping and selected backgrounds (secondary buttons, segmented tracks, icon tiles).
    case subtle
    /// Decorative hairlines between rows and around grouped surfaces (not a control boundary; see `border`).
    case separator

    public var light: RGBHex {
        switch self {
        case .canvas: RGBHex(0xFCFCFA)
        case .surface: RGBHex(0xFFFFFF)
        case .ink: RGBHex(0x171916)
        case .inkSecondary: RGBHex(0x656962)
        // Primary actions are charcoal in light mode (Reachype-style), lime in dark mode.
        case .brand: RGBHex(0x171916)
        case .onBrand: RGBHex(0xFFFFFF)
        case .accent: RGBHex(0xC7F36B)
        // Control boundaries (text fields, outlined buttons): ≥ 3:1 on canvas, surface and subtle.
        case .border: RGBHex(0x878B83)
        case .statusMeets: RGBHex(0x16803D)
        case .statusGaps: RGBHex(0xB45309)
        case .statusCannotConfirm: RGBHex(0x6B6F67)
        case .statusConflicting: RGBHex(0x5E3A9E)
        case .statusBarrier: RGBHex(0xC81E1E)
        case .statusNoData: RGBHex(0x6B6F67)
        case .subtle: RGBHex(0xF2F4EF)
        case .separator: RGBHex(0xE4E6DF)
        }
    }

    public var dark: RGBHex {
        switch self {
        case .canvas: RGBHex(0x111311)
        case .surface: RGBHex(0x1C1E1B)
        case .ink: RGBHex(0xF2F3EE)
        case .inkSecondary: RGBHex(0xA6AAA2)
        case .brand: RGBHex(0xC7F36B)
        case .onBrand: RGBHex(0x171916)
        case .accent: RGBHex(0xC7F36B)
        case .border: RGBHex(0x757A71)
        case .statusMeets: RGBHex(0x5BD08A)
        case .statusGaps: RGBHex(0xF2B54B)
        case .statusCannotConfirm: RGBHex(0xA6AAA2)
        case .statusConflicting: RGBHex(0xC9B3F5)
        case .statusBarrier: RGBHex(0xFF8A80)
        case .statusNoData: RGBHex(0xA6AAA2)
        case .subtle: RGBHex(0x262924)
        case .separator: RGBHex(0x2E312C)
        }
    }

    /// Increase Contrast (Settings › Accessibility › Display): secondary text, borders and separators move towards
    /// ink; status colours deepen (light) or brighten (dark). Tokens not listed keep their normal value.
    public var highContrastLight: RGBHex {
        switch self {
        case .inkSecondary: RGBHex(0x41443F)
        case .border: RGBHex(0x5A5E57)
        case .separator: RGBHex(0xB9BCB3)
        case .statusMeets: RGBHex(0x0F5E2C)
        case .statusGaps: RGBHex(0x8A3F05)
        case .statusCannotConfirm, .statusNoData: RGBHex(0x4A4D46)
        case .statusBarrier: RGBHex(0x9B1515)
        default: light
        }
    }

    public var highContrastDark: RGBHex {
        switch self {
        case .inkSecondary, .statusCannotConfirm, .statusNoData: RGBHex(0xCFD2CA)
        case .border: RGBHex(0x9EA398)
        case .separator: RGBHex(0x51554D)
        case .statusMeets: RGBHex(0x8FE6B0)
        case .statusGaps: RGBHex(0xFFCF7A)
        case .statusBarrier: RGBHex(0xFFB1AA)
        default: dark
        }
    }

    /// Dynamic colour that follows light/dark appearance and Increase Contrast.
    public var color: Color {
        let (light, dark) = (light.uiColor, dark.uiColor)
        let (hcLight, hcDark) = (highContrastLight.uiColor, highContrastDark.uiColor)
        return Color(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark { return high ? hcDark : dark }
            return high ? hcLight : light
        })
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
        /// Text on an `accent` (lime) fill in both appearances: charcoal on lime, 13.87:1.
        public static var onAccent: Color { Color(uiColor: ColorToken.ink.light.uiColor) }
        /// Quiet grouped / selected background.
        public static var subtle: Color { ColorToken.subtle.color }
        /// Decorative hairline.
        public static var separator: Color { ColorToken.separator.color }
    }
}

extension Color {
    /// A fixed (non-adaptive) colour from a token value, e.g. `Color(ColorToken.statusGaps.light)` on camera
    /// surfaces that are dark in both appearances.
    public init(_ hex: RGBHex) {
        self.init(red: hex.red, green: hex.green, blue: hex.blue)
    }
}
