import SwiftUI

// Shared components of the 2026-11 redesign (docs/ui-redesign/03-design-system.md §5).
// They carry no strings of their own: every label comes from the calling feature's catalog.

// MARK: - Buttons

/// Button hierarchy: one `.primary` per context, `.secondary` for alternatives, `.quiet` for inline actions.
public struct ALButtonStyle: ButtonStyle {
    public enum Kind: Sendable { case primary, secondary, quiet, destructive }

    private let kind: Kind
    private let fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ kind: Kind = .primary, fullWidth: Bool = true) {
        self.kind = kind
        self.fullWidth = fullWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        let height = kind == .quiet ? HitArea.minimum : HitArea.primary
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, kind == .quiet ? Spacing.xs : Spacing.l)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background(background, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay {
                if kind == .destructive {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(ColorToken.statusBarrier.color.opacity(0.5), lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }

    private var foreground: Color {
        guard isEnabled else { return Color.al.inkSecondary }
        switch kind {
        case .primary: return Color.al.onBrand
        case .secondary: return Color.al.ink
        case .quiet: return Color.al.brand
        case .destructive: return ColorToken.statusBarrier.color
        }
    }

    private var background: Color {
        switch kind {
        case .primary: isEnabled ? Color.al.brand : Color.al.subtle
        case .secondary: Color.al.subtle
        case .quiet: .clear
        case .destructive: Color.al.surface
        }
    }
}

extension ButtonStyle where Self == ALButtonStyle {
    public static var alPrimary: ALButtonStyle { ALButtonStyle(.primary) }
    public static var alSecondary: ALButtonStyle { ALButtonStyle(.secondary) }
    public static var alQuiet: ALButtonStyle { ALButtonStyle(.quiet, fullWidth: false) }
}

/// Round icon button for floating chrome (map, tour, camera): 44 pt, surface or dark-scrim fill.
public struct ALIconButtonStyle: ButtonStyle {
    public enum Surface: Sendable { case light, scrim }
    private let surface: Surface
    public init(_ surface: Surface = .light) { self.surface = surface }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(surface == .scrim ? Color.white : Color.al.ink)
            .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
            .background(surface == .scrim ? AnyShapeStyle(Color.al.cameraScrim) : AnyShapeStyle(Color.al.surface), in: Circle())
            .overlay(Circle().strokeBorder(surface == .scrim ? Color.white.opacity(0.18) : Color.al.separator, lineWidth: 1))
            .shadow(color: .black.opacity(surface == .scrim ? 0 : 0.10), radius: 10, y: 3)
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

// MARK: - Camera / image overlay colours

extension Color.al {
    /// Dark scrim behind white text and controls on camera and photo surfaces (white on it ≥ 7:1 over any image
    /// because the scrim itself is ≥ 0.72 black).
    public static var cameraScrim: Color { Color.black.opacity(0.72) }
    /// Solid charcoal panel for camera chrome (used instead of glass when Reduce Transparency is on).
    public static var cameraPanel: Color { Color(uiColor: ColorToken.surface.dark.uiColor) }
}

// MARK: - Headers

/// Section heading with an optional supporting line and trailing accessory (e.g. "See all").
public struct SectionHeader<Trailing: View>: View {
    private let title: Text
    private let subtitle: Text?
    private let trailing: Trailing

    public init(_ title: Text, subtitle: Text? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                title
                    .font(.alSectionTitle)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    subtitle
                        .font(.subheadline)
                        .foregroundStyle(Color.al.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SectionHeader where Trailing == EmptyView {
    public init(_ title: Text, subtitle: Text? = nil) {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }
}

// MARK: - Tiles, tags, rows

/// Rounded-square symbol tile (category, feature, mobility context). Decorative: hidden from VoiceOver.
public struct IconTile: View {
    private let systemImage: String
    private let tint: Color
    private let fill: Color
    private let size: CGFloat
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    public init(systemImage: String, tint: Color = Color.al.ink, fill: Color = Color.al.subtle, size: CGFloat = 40) {
        self.systemImage = systemImage
        self.tint = tint
        self.fill = fill
        self.size = size
    }

    public var body: some View {
        let side = min(size * scale, size * 1.8)
        Image(systemName: systemImage)
            .font(.system(size: side * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: side, height: side)
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Small neutral tag ("Photo walkthrough", "3 stops"). Never a status colour.
public struct Tag: View {
    private let text: Text
    private let systemImage: String?

    public init(_ text: Text, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: Spacing.xxs) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            text.fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.al.ink)
        .padding(.horizontal, Spacing.xs + 2)
        .padding(.vertical, Spacing.xxs + 1)
        .background(Color.al.subtle, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// Selectable row for guided choices: tile, title, supporting text and a check circle (selection is shown by the
/// glyph, the ink outline and the `isSelected` trait — never by colour alone).
public struct SelectionRow: View {
    private let title: Text
    private let detail: Text?
    private let systemImage: String?
    private let isSelected: Bool
    private let action: () -> Void

    public init(_ title: Text, detail: Text? = nil, systemImage: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Spacing.s) {
                if let systemImage {
                    IconTile(systemImage: systemImage, tint: Color.al.ink, fill: isSelected ? Color.al.accent : Color.al.subtle, size: 44)
                }
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    title
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.al.ink)
                    if let detail {
                        detail
                            .font(.subheadline)
                            .foregroundStyle(Color.al.inkSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.al.ink : Color.al.border)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.m)
            .frame(minHeight: HitArea.minimum)
            .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(isSelected ? Color.al.ink : Color.al.separator, lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// "Step 1 of 3" progress: segmented bar (decorative) — callers add the spoken text.
public struct StepProgress: View {
    private let current: Int
    private let total: Int

    public init(current: Int, total: Int) {
        self.current = current
        self.total = total
    }

    public var body: some View {
        HStack(spacing: Spacing.xxs) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Capsule()
                    .fill(index < current ? Color.al.ink : Color.al.separator)
                    .frame(width: index == current - 1 ? 28 : 14, height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Divider that uses the hairline token.
public struct Hairline: View {
    public init() {}
    public var body: some View {
        Rectangle().fill(Color.al.separator).frame(height: 1).accessibilityHidden(true)
    }
}

/// Inline notice: glyph + text + optional action; tone sets the glyph colour only (text stays ink).
public struct InlineNotice<Action: View>: View {
    public enum Tone: Sendable { case info, caution, barrier }
    private let text: Text
    private let systemImage: String
    private let tone: Tone
    private let action: Action
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ text: Text, systemImage: String, tone: Tone = .info, @ViewBuilder action: () -> Action) {
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
        self.action = action()
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Image(systemName: systemImage)
                    .foregroundStyle(glyph)
                    .accessibilityHidden(true)
                text
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            action
                .font(.subheadline.weight(.semibold))
                .tint(Color.al.brand)
                .frame(minHeight: HitArea.minimum)
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .alFloating(cornerRadius: Radius.control)
        .accessibilityElement(children: .combine)
    }

    private var glyph: Color {
        switch tone {
        case .info: Color.al.ink
        case .caution: ColorToken.statusGaps.color
        case .barrier: ColorToken.statusBarrier.color
        }
    }
}

extension InlineNotice where Action == EmptyView {
    public init(_ text: Text, systemImage: String, tone: Tone = .info) {
        self.init(text, systemImage: systemImage, tone: tone) { EmptyView() }
    }
}

#Preview("Components") {
    ScrollView {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(Text(verbatim: "Section title"), subtitle: Text(verbatim: "Supporting line"))
            Button(action: {}) { Text(verbatim: "Explore inside") }.buttonStyle(.alPrimary)
            Button(action: {}) { Text(verbatim: "Secondary") }.buttonStyle(.alSecondary)
            HStack { Tag(Text(verbatim: "Photo walkthrough"), systemImage: "photo.on.rectangle"); Tag(Text(verbatim: "3 stops")) }
            SelectionRow(Text(verbatim: "Manual wheelchair"), detail: Text(verbatim: "Step-free entrance, ramps"), systemImage: "figure.roll", isSelected: true) {}
            SelectionRow(Text(verbatim: "Walker or rollator"), detail: nil, systemImage: "figure.walk", isSelected: false) {}
            StepProgress(current: 2, total: 3)
            InlineNotice(Text(verbatim: "Location is off"), systemImage: "location.slash", tone: .caution) { Button(action: {}) { Text(verbatim: "Settings") } }
        }
        .padding(Spacing.page)
    }
    .background(Color.al.canvas)
}
