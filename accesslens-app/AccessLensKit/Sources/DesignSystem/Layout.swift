import SwiftUI

/// 4-pt spacing grid (docs/ui-redesign/03 §4).
public enum Spacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let s: CGFloat = 12
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
    /// Horizontal page inset for scrolling pages (03 §4: 20–24 pt).
    public static let page: CGFloat = 20
}

/// One radius family, continuous corners everywhere (03 §4).
public enum Radius {
    /// Grouped surfaces and cards.
    public static let card: CGFloat = 20
    /// Buttons, text fields, segmented tracks, banners.
    public static let control: CGFloat = 14
    /// Icon tiles and small thumbnails.
    public static let tile: CGFloat = 12
}

/// Minimum hit area (Apple HIG).
public enum HitArea {
    public static let minimum: CGFloat = 44
    /// Primary action height at the default text size; grows with Dynamic Type (03 §4).
    public static let primary: CGFloat = 54
}

/// Typography uses SwiftUI text styles only, so Dynamic Type scales everything. No fixed font sizes.
extension Font {
    /// Page title inside scrolling content (≈ 34 pt at the default size).
    public static let alPageTitle: Font = .largeTitle.weight(.bold)
    /// Section heading (≈ 20–22 pt).
    public static let alSectionTitle: Font = .title3.weight(.bold)
}

extension View {
    /// Grouped surface: white (dark: raised charcoal) panel, 20 pt continuous corners and a decorative hairline.
    /// A card is a container, not a control, so its outline does not need 3:1 (WCAG 1.4.11); controls inside keep
    /// their own boundaries.
    public func alCard() -> some View {
        padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .alSurface()
    }

    /// The card background and hairline without padding (rows that manage their own insets).
    public func alSurface(cornerRadius: CGFloat = Radius.card) -> some View {
        background(Color.al.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.al.separator, lineWidth: 1)
                    .accessibilityHidden(true)
            )
    }

    /// Floating control over a map or image: surface fill with a soft shadow (no glass, so text contrast is fixed).
    public func alFloating(cornerRadius: CGFloat = Radius.control) -> some View {
        background(Color.al.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.al.separator, lineWidth: 1)
                    .accessibilityHidden(true)
            )
            .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
    }
}

extension View {
    /// iOS 26's *hard* scroll-edge style at the given edges: content that scrolls under a bar is covered by an
    /// opaque backdrop instead of fading through it (faded text under a bar is unreadable). No-op before iOS 26.
    @ViewBuilder
    public func alHardScrollEdge(_ edges: Edge.Set) -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectStyle(.hard, for: edges)
        } else {
            self
        }
    }
}
