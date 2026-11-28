import DesignSystem
import Domain
import SwiftUI

/// Status presentation for a place: its personal status, or the neutral "Set your must-haves" style without a profile.
struct PlaceStatusPresentation {
    let status: SuitabilityStatus
    let style: StatusStyle

    init(place: PlaceSummary) {
        status = place.suitability?.status ?? .noMustHavesSet
        style = StatusStyle(status: status)
    }
}

/// Map pin (redesign 05 §1): a white-haloed disc. With a personal result the disc carries the status glyph on the
/// status colour (shape + colour, never colour alone); without a profile it shows the category symbol on ink, so
/// the map is not covered in "set your needs" glyphs. Unassessed places get a dashed ring. The selected pin grows
/// and shows its name. Pins use light-appearance values, which carry white glyphs at ≥ 5:1 (DesignSystemTests).
struct PlacePin: View {
    let place: PlaceSummary
    let isSelected: Bool

    var body: some View {
        let presentation = PlaceStatusPresentation(place: place)
        let personal = presentation.status != .noMustHavesSet
        let fill = personal ? RGBHexColor.color(presentation.style.token.light) : RGBHexColor.color(ColorToken.ink.light)
        let glyph = personal ? presentation.style.systemImage : CategorySymbol.name(for: place.category)
        let side: CGFloat = isSelected ? 44 : 34
        VStack(spacing: 3) {
            ZStack {
                if presentation.status == .noData {
                    Circle().fill(Color.white)
                    Circle().strokeBorder(fill, style: StrokeStyle(lineWidth: 2.5, dash: [4, 3]))
                } else {
                    Circle().fill(fill)
                }
                Image(systemName: glyph)
                    .font(.system(size: side * 0.42, weight: .bold))
                    .foregroundStyle(presentation.status == .noData ? fill : Color.white)
                if presentation.style.showsGapDot {
                    Circle()
                        .fill(RGBHexColor.color(ColorToken.statusGaps.light))
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                        .frame(width: 11, height: 11)
                        .offset(x: side * 0.34, y: -side * 0.34)
                }
            }
            .frame(width: side, height: side)
            .background(Circle().fill(Color.white).padding(-3))
            .shadow(color: .black.opacity(0.22), radius: isSelected ? 6 : 3, y: isSelected ? 3 : 1)
            if isSelected {
                Text(place.name)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(RGBHexColor.color(ColorToken.ink.light))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 140)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            if place.isFixture {
                Text(verbatim: "FX")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(RGBHexColor.color(ColorToken.ink.light))
                    .padding(.horizontal, 4)
                    .background(Color.white, in: Capsule())
                    .overlay(Capsule().strokeBorder(RGBHexColor.color(ColorToken.border.light), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5])))
            }
        }
        // The pin is a fixed-size map symbol; its text alternative is the accessibility label and the List view.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ExploreText.accessibilityLabel(for: place, status: presentation.style.label)))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("pin-\(place.id.uuidString.lowercased())")
    }
}

enum RGBHexColor {
    static func color(_ hex: RGBHex) -> Color { Color(red: hex.red, green: hex.green, blue: hex.blue) }
}

/// "Education · 350 m" — category and distance on one quiet line.
enum PlaceMetaLine {
    static func text(_ place: PlaceSummary, distanceMeters: Double?) -> String {
        var parts = [CategoryText.label(for: place.category)]
        // Under ~20 m the phone's own location error dominates ("0 ft" read like a bug); say nothing instead.
        if let distanceMeters, distanceMeters >= 20 {
            parts.append(Measurement(value: distanceMeters, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road)))
        }
        return parts.joined(separator: " · ")
    }
}

/// List row (redesign 05 §1): category tile, name, category · distance, the personal status with its lead reason,
/// then quiet evidence and tour lines. Without a profile the status line is omitted (the bottom chip invites
/// setting needs once instead of on every row).
struct ExplorePlaceRow: View {
    let place: PlaceSummary
    let distanceMeters: Double?

    var body: some View {
        let presentation = PlaceStatusPresentation(place: place)
        HStack(alignment: .top, spacing: Spacing.s) {
            IconTile(systemImage: CategorySymbol.name(for: place.category), size: 44)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(place.name)
                    .font(.headline)
                    .foregroundStyle(Color.al.ink)
                Text(PlaceMetaLine.text(place, distanceMeters: distanceMeters))
                    .font(.subheadline)
                    .foregroundStyle(Color.al.inkSecondary)
                if presentation.status != .noMustHavesSet {
                    StatusLine(style: presentation.style)
                        .padding(.top, Spacing.xxs)
                }
                if let lead = place.suitability?.lead {
                    Text(ExploreText.lead(lead))
                        .font(.subheadline)
                        .foregroundStyle(Color.al.ink)
                }
                PlaceRowFootnotes(place: place)
                    .padding(.top, Spacing.xxs)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: HitArea.minimum)
    }
}

/// Evidence count, tour availability and the fixture label; wraps at large text sizes.
struct PlaceRowFootnotes: View {
    let place: PlaceSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.xs))
        layout {
            if place.hasTour == true {
                Tag(Text("Indoor tour", bundle: .module), systemImage: "photo.on.rectangle.angled")
            }
            if place.isFixture { FixtureLabel() }
            Text(ExploreText.evidenceLine(place))
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Status glyph + label that wraps at every text size (list rows, place card).
struct StatusLine: View {
    let style: StatusStyle

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: style.systemImage)
                .foregroundStyle(style.showsGapDot ? ColorToken.statusMeets.color : style.token.color)
                .overlay(alignment: .topTrailing) {
                    if style.showsGapDot {
                        Circle().fill(ColorToken.statusGaps.color).frame(width: 7, height: 7).offset(x: 2, y: -2)
                    }
                }
                .accessibilityHidden(true)
            Text(style.label)
                .foregroundStyle(style.token.color)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.semibold))
    }
}

/// Selected-pin card on the map (replaces the old modal preview sheet): it stays above the tab bar, keeps the map
/// interactive, and has one primary action. Close (or tapping elsewhere on the map) clears the selection.
struct PlaceCard: View {
    let place: PlaceSummary
    let distanceMeters: Double?
    let onOpen: () -> Void
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let presentation = PlaceStatusPresentation(place: place)
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .top, spacing: Spacing.s) {
                IconTile(systemImage: CategorySymbol.name(for: place.category), size: 44)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(place.name)
                        .font(.headline)
                        .foregroundStyle(Color.al.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(PlaceMetaLine.text(place, distanceMeters: distanceMeters))
                        .font(.subheadline)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.al.ink)
                        .frame(width: 30, height: 30)
                        .background(Color.al.subtle, in: Circle())
                        .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, -Spacing.xs)
                .padding(.trailing, -Spacing.xs)
                .accessibilityLabel(Text("Close", bundle: .module))
                .accessibilityIdentifier("explore.preview.close")
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                StatusLine(style: presentation.style)
                // At accessibility sizes the card keeps only name, status and the action, so it never pushes the
                // bottom controls under the tab bar (screenshot review, en-ax-01); the rest is on the place page.
                if !dynamicTypeSize.isAccessibilitySize, let lead = place.suitability?.lead {
                    Text(ExploreText.lead(lead))
                        .font(.subheadline)
                        .foregroundStyle(Color.al.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            if !dynamicTypeSize.isAccessibilitySize {
                PlaceRowFootnotes(place: place)
            }
            Button(action: onOpen) {
                Text("View place", bundle: .module)
            }
            .buttonStyle(.alPrimary)
            .accessibilityIdentifier("explore.preview.open")
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .alFloating(cornerRadius: Radius.card)
        .accessibilityElement(children: .contain)
    }
}

enum CategoryText {
    static func label(for category: PlaceCategory) -> String {
        switch category {
        case .education: String(localized: "Education", bundle: .module)
        case .government: String(localized: "Government", bundle: .module)
        case .health: String(localized: "Health", bundle: .module)
        case .culture: String(localized: "Culture", bundle: .module)
        case .foodDrink: String(localized: "Food and drink", bundle: .module)
        case .retail: String(localized: "Shop", bundle: .module)
        case .transportHub: String(localized: "Transport", bundle: .module)
        case .park: String(localized: "Park", bundle: .module)
        case .sports: String(localized: "Sports", bundle: .module)
        case .religious: String(localized: "Place of worship", bundle: .module)
        case .office: String(localized: "Office", bundle: .module)
        case .accommodation: String(localized: "Accommodation", bundle: .module)
        case .other, .unknown: String(localized: "Other", bundle: .module)
        }
    }
}
