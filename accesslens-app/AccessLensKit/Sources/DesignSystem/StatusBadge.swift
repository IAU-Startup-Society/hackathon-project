import Domain
import SwiftUI

/// Presentation of a personal status: glyph + text + colour; colour is never the only signal (04 §6, 08 §7.4).
public struct StatusStyle: Sendable, Equatable {
    public let label: String
    public let systemImage: String
    public let token: ColorToken
    /// "Meets · gaps" adds an amber dot to the check glyph.
    public let showsGapDot: Bool

    public init(status: SuitabilityStatus) {
        switch status {
        case .meetsMustHaves:
            self.init(String(localized: "Meets your must-haves", bundle: .module), "checkmark.circle.fill", .statusMeets)
        case .meetsMustHavesWithGaps:
            self.init(String(localized: "Meets must-haves · some gaps", bundle: .module), "checkmark.circle", .statusGaps, gapDot: true)
        case .cannotConfirm:
            self.init(String(localized: "Can't confirm your must-haves", bundle: .module), "questionmark.circle.fill", .statusCannotConfirm)
        case .barrier:
            self.init(String(localized: "Barrier for your must-haves", bundle: .module), "exclamationmark.triangle.fill", .statusBarrier)
        case .noMustHavesSet:
            self.init(String(localized: "Set your must-haves for a personal result", bundle: .module), "slider.horizontal.3", .inkSecondary)
        case .noData:
            self.init(String(localized: "No accessibility info yet", bundle: .module), "circle.dashed", .statusNoData)
        case .unknown:
            self.init(String(localized: "Status not available in this app version", bundle: .module), "questionmark.circle", .inkSecondary)
        }
    }

    private init(_ label: String, _ systemImage: String, _ token: ColorToken, gapDot: Bool = false) {
        self.label = label
        self.systemImage = systemImage
        self.token = token
        self.showsGapDot = gapDot
    }
}

public struct StatusBadge: View {
    private let style: StatusStyle

    public init(status: SuitabilityStatus) {
        self.style = StatusStyle(status: status)
    }

    public var body: some View {
        Label {
            Text(style.label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(style.token.color)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: style.systemImage)
                .foregroundStyle(style.showsGapDot ? ColorToken.statusMeets.color : style.token.color)
                .overlay(alignment: .topTrailing) {
                    if style.showsGapDot {
                        Circle()
                            .fill(ColorToken.statusGaps.color)
                            .frame(width: 7, height: 7)
                            .offset(x: 2, y: -2)
                    }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(style.label))
    }
}

#Preview("Statuses") {
    VStack(alignment: .leading, spacing: Spacing.s) {
        ForEach([SuitabilityStatus.meetsMustHaves, .meetsMustHavesWithGaps, .cannotConfirm, .barrier, .noMustHavesSet, .noData, .unknown("NEW")], id: \.rawValue) {
            StatusBadge(status: $0)
        }
    }
    .padding()
    .background(Color.al.canvas)
}
