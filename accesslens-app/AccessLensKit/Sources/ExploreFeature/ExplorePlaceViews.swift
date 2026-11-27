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

/// Map pin (04 §5.3): glyph on a status-coloured disc, white halo against map tiles, 44 pt hit area.
/// Pins always use the light-appearance token values, which carry the white glyph at ≥ 6:1 (04 §6 pin column).
struct PlacePin: View {
    let place: PlaceSummary
    let isSelected: Bool

    var body: some View {
        let presentation = PlaceStatusPresentation(place: place)
        let fill = RGBHexColor.color(presentation.style.token.light)
        VStack(spacing: 2) {
            ZStack {
                if presentation.status == .noData {
                    Circle().fill(Color.white)
                    Circle().strokeBorder(fill, style: StrokeStyle(lineWidth: 2.5, dash: [4, 3]))
                } else {
                    Circle().fill(fill)
                }
                Image(systemName: presentation.style.systemImage)
                    .font(.body.weight(.bold))
                    .foregroundStyle(presentation.status == .noData ? fill : Color.white)
                if presentation.style.showsGapDot {
                    Circle()
                        .fill(RGBHexColor.color(ColorToken.statusGaps.light))
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                        .frame(width: 11, height: 11)
                        .offset(x: 11, y: -11)
                }
            }
            .frame(width: isSelected ? 40 : 34, height: isSelected ? 40 : 34)
            .background(Circle().fill(Color.white).padding(-3))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            if place.isFixture {
                Text(verbatim: "FX")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.al.onAccent)
                    .padding(.horizontal, 4)
                    .background(Color.al.accent, in: Capsule())
            }
        }
        // The pin is a fixed-size map symbol; its text alternative is the accessibility label and the List view.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ExploreText.accessibilityLabel(for: place, status: presentation.style.label)))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("pin-\(place.id.uuidString.lowercased())")
    }
}

enum RGBHexColor {
    static func color(_ hex: RGBHex) -> Color { Color(red: hex.red, green: hex.green, blue: hex.blue) }
}

/// List and preview row content: name, category, status, lead reason, evidence, distance, fixture label.
struct ExplorePlaceSummaryView: View {
    let place: PlaceSummary
    let distanceMeters: Double?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(place.name)
                .font(.headline)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(CategoryText.label(for: place.category))
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
            StatusLine(style: PlaceStatusPresentation(place: place).style)
            if let lead = place.suitability?.lead {
                Text(ExploreText.lead(lead))
                    .font(.subheadline)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
            layout {
                if place.isFixture { FixtureLabel() }
                Text(ExploreText.evidenceLine(place))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let distanceMeters {
                    Text(ExploreText.distance(meters: distanceMeters))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.al.inkSecondary)
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
        .frame(maxWidth: .infinity, minHeight: HitArea.minimum, alignment: .leading)
    }
}

/// Status glyph + label that wraps at every text size (list rows, preview).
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

/// Preview sheet for a selected pin (04 §5.3, medium detent).
struct PlacePreviewSheet: View {
    let place: PlaceSummary
    let distanceMeters: Double?
    let onOpen: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                ExplorePlaceSummaryView(place: place, distanceMeters: distanceMeters)
                    .accessibilityElement(children: .combine)
                Button(action: onOpen) {
                    Text("Open", bundle: .module)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.al.brand)
                .foregroundStyle(Color.al.onBrand)
                .accessibilityIdentifier("explore.preview.open")
            }
            .padding(Spacing.m)
        }
        .background(Color.al.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
