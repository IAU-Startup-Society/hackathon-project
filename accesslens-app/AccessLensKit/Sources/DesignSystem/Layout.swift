import SwiftUI

/// 4-pt spacing grid (04 §7.2).
public enum Spacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let s: CGFloat = 12
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
}

public enum Radius {
    /// Cards (04 §7.2). Sheets and buttons keep system defaults.
    public static let card: CGFloat = 12
}

/// Minimum hit area (Apple HIG, 04 §8).
public enum HitArea {
    public static let minimum: CGFloat = 44
}

/// Typography uses SwiftUI text styles only, so Dynamic Type scales everything (04 §7.2).
/// No fixed font sizes anywhere in the app.
extension View {
    /// Card container: surface fill, 12 pt corners and a ≥ 3:1 border (dark cards are only 1.17:1 vs canvas).
    public func alCard() -> some View {
        padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Color.al.border.opacity(0.6), lineWidth: 1))
    }
}
