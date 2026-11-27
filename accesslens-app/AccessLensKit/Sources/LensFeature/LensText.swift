import Domain
import Foundation
import SpatialKit

/// Looks a string up in this module's `Localizable.xcstrings` (English keys, Turkish translations).
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}

/// Plain-language names for features, attributes and states (04 §10). Terms are consistent across the app:
/// "Suggestion" until a person confirms, "Confirmed" after. Nothing here claims a measurement, compliance or that a
/// place is clear (10 §8).
public enum LensText {
    public static func featureName(_ type: FeatureType) -> String {
        switch type {
        case .entrance: L("Entrance")
        case .stairs: L("Stairs")
        case .step: L("Step")
        case .threshold: L("Threshold")
        case .ramp: L("Ramp")
        case .curbRamp: L("Curb ramp")
        case .raisedCurb: L("Raised curb")
        case .door: L("Door")
        case .handrail: L("Handrail")
        case .elevator: L("Elevator")
        case .platformLift: L("Platform lift")
        case .escalator: L("Escalator")
        case .passage: L("Passage")
        case .passageNarrowing: L("Narrow passage")
        case .surface: L("Surface")
        case .obstruction: L("Obstruction")
        case .seating: L("Seating")
        case .accessibleRestroom: L("Accessible restroom sign")
        case .accessibleParking: L("Accessible parking sign")
        case .routeCheck: L("Route check")
        case .placeSurvey: L("Place survey")
        case .unknown: L("Other feature")
        }
    }

    public static func featureSymbol(_ type: FeatureType) -> String {
        switch type {
        case .entrance: "door.left.hand.open"
        case .stairs, .step: "stairs"
        case .threshold: "rectangle.bottomhalf.filled"
        case .ramp, .curbRamp: "arrow.up.right"
        case .raisedCurb: "square.bottomhalf.filled"
        case .door: "door.left.hand.closed"
        case .handrail: "hand.raised"
        case .elevator: "arrow.up.arrow.down.square"
        case .platformLift: "arrow.up.square"
        case .escalator: "arrow.up.forward.square"
        case .passage, .passageNarrowing: "arrow.left.and.right"
        case .surface: "square.grid.3x3"
        case .obstruction: "exclamationmark.triangle"
        case .seating: "chair"
        case .accessibleRestroom: "toilet"
        case .accessibleParking: "parkingsign"
        case .routeCheck: "point.topleft.down.to.point.bottomright.curvepath"
        case .placeSurvey: "list.clipboard"
        case .unknown: "questionmark.square"
        }
    }

    /// Key attribute for the AR label and tray row, e.g. "4 visible steps". Never a measurement.
    public static func keyAttribute(_ finding: Finding) -> String? {
        let a = finding.attributes
        switch finding.featureType {
        case .stairs, .step:
            guard let n = a.visibleStepCount else { return nil }
            return L("\(n) visible steps")
        case .door:
            return a.doorOperation.map(doorOperation)
        case .handrail:
            return a.sides.map(handrailSides)
        case .surface:
            return a.condition.map(surfaceCondition)
        case .obstruction:
            return a.kind.map(obstructionKind)
        case .entrance:
            switch a.stepFreeRoute {
            case .yes: return L("Way in without steps")
            case .no: return L("No way in without steps")
            case nil: return nil
            }
        default:
            return nil
        }
    }

    public static func reviewLabel(_ finding: Finding) -> String {
        switch finding.reviewState {
        case .confirmed, .corrected: L("Confirmed")
        case .rejected: L("Not this")
        default: finding.origin == .aiSuggested ? L("Suggestion") : L("Added by you")
        }
    }

    /// "Stairs · 4 visible steps · Suggestion" (04 §5.5).
    public static func label(_ finding: Finding) -> String {
        [featureName(finding.featureType), keyAttribute(finding), reviewLabel(finding)].compactMap { $0 }.joined(separator: " · ")
    }

    public static func limitation(_ l: FindingLimitation) -> String {
        switch l {
        case .partiallyOutOfFrame: L("Partly out of frame")
        case .occluded: L("Partly hidden")
        case .lowLight: L("Low light")
        case .glareOrReflection: L("Glare or reflection")
        case .perspectiveDistortion: L("Seen at an angle")
        case .scaleNotDeterminable: L("Size can't be judged from the photo")
        case .farAway: L("Far away")
        case .unknown: L("Other limitation")
        }
    }

    public static func visibility(_ v: FindingVisibility) -> String {
        switch v {
        case .clearlyVisible: L("Clearly visible")
        case .partiallyVisible: L("Partly visible")
        case .uncertain: L("Uncertain")
        case .unknown: L("Visibility not stated")
        }
    }

    public static func handrail(_ h: HandrailPresence) -> String {
        switch h {
        case .present: L("Present")
        case .absent: L("Not seen")
        case .notVisible: L("Can't see")
        }
    }

    public static func handrailSides(_ s: HandrailSides) -> String {
        switch s {
        case .left: L("Left side")
        case .right: L("Right side")
        case .both: L("Both sides")
        case .unclear: L("Side unclear")
        }
    }

    public static func doorOperation(_ d: DoorOperation) -> String {
        switch d {
        case .automaticSliding: L("Automatic sliding")
        case .automaticSwing: L("Automatic swing")
        case .poweredButton: L("Push-button opener")
        case .manualSwing: L("Manual swing")
        case .manualSliding: L("Manual sliding")
        case .revolving: L("Revolving")
        case .unclear: L("Opening unclear")
        }
    }

    public static func surfaceCondition(_ c: SurfaceCondition) -> String {
        switch c {
        case .firmEven: L("Firm and even")
        case .uneven: L("Uneven")
        case .loose: L("Loose")
        case .damaged: L("Damaged")
        case .wet: L("Wet")
        case .unclear: L("Condition unclear")
        }
    }

    public static func obstructionKind(_ k: ObstructionKind) -> String {
        switch k {
        case .bin: L("Bin")
        case .furniture: L("Furniture")
        case .vehicle: L("Vehicle")
        case .construction: L("Construction")
        case .goods: L("Goods")
        case .other: L("Other object")
        }
    }

    public static func blocksPassage(_ b: BlocksPassage) -> String {
        switch b {
        case .fully: L("Blocks the way")
        case .partially: L("Partly in the way")
        case .unclear: L("Unclear")
        }
    }

    public static func operational(_ s: OperationalStatus) -> String {
        switch s {
        case .operational: L("Working")
        case .outOfService: L("Out of service")
        }
    }

    public static func via(_ v: StepFreeVia) -> String {
        switch v {
        case .level: L("Level")
        case .ramp: L("Ramp")
        case .platformLift: L("Platform lift")
        case .elevator: L("Elevator")
        }
    }

    /// Why a finding has no marker (09 §3.4, §3.3 step 6), in plain words.
    public static func notPlaced(_ reason: NotPlacedReason) -> String {
        switch reason {
        case .keyframeExpired, .responseTooLate: L("Not placed: the result came too late")
        case .epochChanged: L("Not placed: tracking restarted")
        case .trackingNotNormalAtCapture: L("Not placed: tracking wasn't ready")
        case .lensLeft: L("Not placed: you left Lens")
        case .invalidRegion: L("Not placed: no area marked in the photo")
        case .arUnavailable: L("Not placed: AR isn't available")
        case .tooFewHits, .spreadTooLarge, .distanceOutOfRange, .reprojectionOutsideBox: L("Not placed: couldn't find the surface")
        case .noSurfaceHit: L("No surface there. Aim at a textured surface and try again")
        case .markerLimitReached: L("Not placed: marker limit reached")
        }
    }

    public static func providerName(_ provider: AIProvider) -> String {
        switch provider {
        case .gemini: "Google Gemini"
        case .openai: "OpenAI"
        case .anthropic: "Anthropic Claude"
        case .fixture: L("Demo mode")
        case .unknown(let raw): raw
        }
    }
}
