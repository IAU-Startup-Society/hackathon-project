import Domain
import Foundation
import simd

// Traversability and personalised path relevance (docs/live-2/phases/phase-04-traversability-and-personalization.md).
//
// The question is not "is there a chair?" but "does this chair restrict *this person's* likely movement?". The engine
// combines (1) where the object meets the floor, measured against an AR plane when possible, (2) an estimated
// movement corridor ahead of the camera, (3) the person's editable AccessDNA needs, and (4) optional cloud semantics.
// It never says a path is clear or safe: no finding is not evidence of no barrier.

/// What the person's profile asks of the path ahead. Built from the active AccessDNA profile; every field is the
/// person's own setting, never a guessed body measurement.
public struct MobilityNeeds: Sendable, Equatable {
    /// Steps / stairs are a barrier (profile `maxSteps == 0`, or R01 critical).
    public var stepFreeRequired: Bool
    /// The person's own clear width (AccessDNA `aidClearWidthCm`), metres. nil = not set.
    public var clearWidthM: Double?
    /// Handrails matter (R02 not off).
    public var handrailPreferred: Bool
    /// Firm, even surfaces matter (R12 not off).
    public var stableGroundPreferred: Bool
    /// Rest points matter (R11 not off).
    public var restPointsPreferred: Bool
    /// Profile name for the UI chip (nil = no profile).
    public var profileName: String?

    /// Width of the analysis corridor when the person has not set their own width. **Not a requirement or standard**:
    /// only the width of the region the app looks at, shown as "estimated" in the UI.
    public static let defaultAnalysisWidthM = 0.9
    /// Extra margin on each side in which an object counts as "at the edge" of the corridor.
    public static let edgeMarginM = 0.25

    public init(
        stepFreeRequired: Bool = false, clearWidthM: Double? = nil, handrailPreferred: Bool = false,
        stableGroundPreferred: Bool = false, restPointsPreferred: Bool = false, profileName: String? = nil
    ) {
        self.stepFreeRequired = stepFreeRequired
        self.clearWidthM = clearWidthM
        self.handrailPreferred = handrailPreferred
        self.stableGroundPreferred = stableGroundPreferred
        self.restPointsPreferred = restPointsPreferred
        self.profileName = profileName
    }

    /// No profile: nothing is assumed about the person.
    public static let unspecified = MobilityNeeds()

    public var corridorWidthM: Double { clearWidthM ?? Self.defaultAnalysisWidthM }
    public var widthIsPersonal: Bool { clearWidthM != nil }

    /// From an AccessDNA profile body. Presets are conveniences: every value here is editable by the person.
    public init(profile: NeedsProfileBody, name: String?) {
        let importance = { (id: RequirementID) in profile.settings[id] ?? .off }
        self.init(
            stepFreeRequired: profile.parameters.maxSteps == 0 || (importance(.r01) == .critical && profile.parameters.maxSteps == nil),
            clearWidthM: profile.parameters.aidClearWidthCm.map { $0 / 100 },
            handrailPreferred: importance(.r02) != .off,
            stableGroundPreferred: importance(.r12) != .off,
            restPointsPreferred: importance(.r11) != .off,
            profileName: name
        )
    }

    /// Codes for the cloud prompt (`LiveNeed`).
    public var cloudCodes: [String] {
        var codes: [String] = []
        if stepFreeRequired { codes.append("step_free_required") }
        if widthIsPersonal { codes.append("wide_clearance_required") }
        if handrailPreferred { codes.append("handrail_preferred") }
        if stableGroundPreferred { codes.append("stable_ground_preferred") }
        if restPointsPreferred { codes.append("rest_points_preferred") }
        return codes
    }
}

/// How the object's floor contact was located.
public enum GeometryQuality: String, Sendable, Hashable {
    /// Raycast hit a detected horizontal plane (metres, still approximate).
    case measuredPlane
    /// Raycast hit an *estimated* plane (ARKit's guess before a plane exists) — metric but rough.
    case estimatedPlane
    /// No usable floor geometry: only the image position is known.
    case imageOnly
    /// Neither (e.g. the object does not touch the floor in the image).
    case none
}

/// The object's floor contact in a frame aligned with the camera's horizontal heading: +forward ahead, +lateral right.
public struct GroundRelation: Sendable, Equatable {
    /// Metres ahead along the camera heading (to the nearest contact point).
    public var forwardM: Double
    /// Lateral extent of the contact footprint, metres (left < right).
    public var lateralMinM: Double
    public var lateralMaxM: Double
    public var quality: GeometryQuality

    public init(forwardM: Double, lateralMinM: Double, lateralMaxM: Double, quality: GeometryQuality) {
        self.forwardM = forwardM
        self.lateralMinM = min(lateralMinM, lateralMaxM)
        self.lateralMaxM = max(lateralMinM, lateralMaxM)
        self.quality = quality
    }

    /// Ground-frame relation of world points as seen from `cameraTransform`. nil when the camera points almost
    /// straight up or down (no meaningful horizontal heading).
    public static func make(worldPoints: [SIMD3<Float>], cameraTransform: simd_float4x4, quality: GeometryQuality) -> GroundRelation? {
        guard !worldPoints.isEmpty, let frame = HeadingFrame(cameraTransform: cameraTransform) else { return nil }
        let local = worldPoints.map(frame.local)
        let forward = local.map(\.x).min()!
        let lats = local.map(\.y)
        return GroundRelation(forwardM: forward, lateralMinM: lats.min()!, lateralMaxM: lats.max()!, quality: quality)
    }
}

/// The camera's horizontal heading frame (gravity-aligned, ARKit world y up).
public struct HeadingFrame: Sendable, Equatable {
    public let origin: SIMD3<Float>
    public let forward: SIMD3<Float>
    public let right: SIMD3<Float>

    /// nil when the camera's view direction is within ~17° of vertical (|horizontal component| < 0.3).
    public init?(cameraTransform t: simd_float4x4) {
        let look = -SIMD3(t.columns.2.x, t.columns.2.y, t.columns.2.z)
        let flat = SIMD3<Float>(look.x, 0, look.z)
        let len = simd_length(flat)
        guard len >= 0.3 else { return nil }
        forward = flat / len
        right = SIMD3(-forward.z, 0, forward.x)
        origin = SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
    }

    /// (forward, lateral) metres of a world point.
    public func local(_ p: SIMD3<Float>) -> SIMD2<Double> {
        let d = p - origin
        return SIMD2(Double(simd_dot(d, forward)), Double(simd_dot(d, right)))
    }
}

/// Coded semantic hint from the cloud (`LiveObservation`), already associated with a track.
public struct SemanticHint: Sendable, Equatable {
    public enum PathRelation: String, Sendable { case inWalkway = "in_walkway", atEdge = "at_walkway_edge", away = "away_from_walkway", unclear }
    public enum Impact: String, Sendable {
        case mayBlock = "may_block_passage", mayNarrow = "may_narrow_passage", levelChange = "level_change"
        case tripHazard = "trip_hazard", surfaceIssue = "surface_issue", positive = "positive_access_feature"
        case noneApparent = "none_apparent", unclear
    }

    /// Cloud category code (`LiveCategory`), e.g. `chair`, `cable`, `unknown_object`.
    public var category: String
    public var pathRelation: PathRelation
    public var impact: Impact
    public var receivedAt: TimeInterval
    public var isFixture: Bool

    public init(category: String, pathRelation: PathRelation, impact: Impact, receivedAt: TimeInterval, isFixture: Bool = false) {
        self.category = category
        self.pathRelation = pathRelation
        self.impact = impact
        self.receivedAt = receivedAt
        self.isFixture = isFixture
    }
}

/// Result states — distinct on purpose; `unknown` is not "fine".
public enum AssessmentState: String, Sendable, Hashable {
    /// Seen, located on the floor inside the estimated corridor with metric geometry: likely in the way.
    case observedObstruction
    /// May restrict movement (edge of the corridor, no metric geometry, unknown category, level change…).
    case potentialBarrier
    /// A visible feature that may help (ramp, handrail, elevator) — never a promise of a usable route.
    case positiveFeature
    /// Seen, but outside the estimated corridor.
    case outsideEstimatedPath
    /// Not enough evidence to say where it is relative to the path.
    case unknown

    /// For ordering and for "what to show first".
    public var rank: Int {
        switch self {
        case .observedObstruction: 4
        case .potentialBarrier: 3
        case .unknown: 2
        case .positiveFeature: 1
        case .outsideEstimatedPath: 0
        }
    }
}

/// Why — shown as short phrases and used in tests. Several may apply.
public enum AssessmentReason: String, Sendable, Hashable, CaseIterable {
    case inEstimatedPath, atPathEdge, outsideEstimatedPath, tooFarToMatter
    case levelChangeNeedsStepFree, levelChange, doorAhead, personMoving, unknownCategory
    case cloudSaysInWalkway, cloudSaysAtEdge, cloudSaysAwayFromWalkway, cloudSaysPositive
    case metricFromPlane, roughMetricFromEstimatedPlane, imageOnly, notOnFloor
    case clearanceNotMeasured, directionFromCameraOnly, trackingLimited, notYetConfirmed
    /// Path first (docs/path-first/05 §2.4): judged against the observed candidate passage.
    case inObservedPassage, endsObservedPassage, outsideObservedPassage
}

public struct Assessment: Sendable, Equatable {
    public var state: AssessmentState
    public var reasons: [AssessmentReason]
    public var forwardM: Double?
    public var lateralM: Double?
    public var geometry: GeometryQuality

    public func has(_ r: AssessmentReason) -> Bool { reasons.contains(r) }
}

/// Inputs for one object in one frame.
public struct TraversabilityInput: Sendable, Equatable {
    public var objectClass: LiveObjectClass
    public var ground: GroundRelation?
    /// Image footprint (upright-normalised) and floor-contact ratio, for the image-only fallback.
    public var footprint: GroundFootprint?
    public var floorContact: Double
    public var semantic: SemanticHint?
    /// The track has been seen in enough frames to be shown as solid.
    public var confirmed: Bool
    public var trackingNormal: Bool
    /// Relation to the observed candidate passage, when one exists. Replaces the camera-heading corridor band:
    /// objects beside the passage are quiet, objects that end it are relevant.
    public var passageRelation: PassageRelation?

    public init(
        objectClass: LiveObjectClass, ground: GroundRelation?, footprint: GroundFootprint?, floorContact: Double,
        semantic: SemanticHint?, confirmed: Bool, trackingNormal: Bool, passageRelation: PassageRelation? = nil
    ) {
        self.passageRelation = passageRelation
        self.objectClass = objectClass
        self.ground = ground
        self.footprint = footprint
        self.floorContact = floorContact
        self.semantic = semantic
        self.confirmed = confirmed
        self.trackingNormal = trackingNormal
    }
}

/// Pure, deterministic rules (no LLM in the final classification). See phase-04 doc for the table.
public struct TraversabilityEngine: Sendable {
    /// Objects further ahead than this are not judged against the corridor yet.
    public var maxRangeM = 4.5
    /// Image-only corridor: central band of the image (upright x) and lower part (y) where the floor ahead usually is.
    public var imageBand: ClosedRange<Double> = 0.3...0.7
    public var imageEdgeBand: ClosedRange<Double> = 0.18...0.82
    public var imageMinFootY = 0.45
    /// Doors and people seen from the image alone must be nearer before they count: a doorway at the end of a
    /// corridor or people sitting at the back of a room are not "in the way" yet.
    public var imageMinFootYDoor = 0.6
    public var imageMinFootYPerson = 0.55
    public var minFloorContact = 0.3

    public init() {}

    private enum Relation { case inPath, atEdge, outside, tooFar, unknown }

    public func assess(_ input: TraversabilityInput, needs: MobilityNeeds) -> Assessment {
        var reasons: [AssessmentReason] = []
        var forward: Double?, lateral: Double?
        var geometry = GeometryQuality.none

        // Positive features come only from evidence (cloud semantic on a located object).
        if let s = input.semantic, s.impact == .positive {
            return Assessment(state: .positiveFeature, reasons: [.cloudSaysPositive, .clearanceNotMeasured], forwardM: input.ground?.forwardM, lateralM: nil, geometry: input.ground?.quality ?? .imageOnly)
        }

        // 1. Where is it relative to the estimated corridor?
        var relation = Relation.unknown
        if let g = input.ground, input.trackingNormal {
            geometry = g.quality
            forward = g.forwardM
            lateral = (g.lateralMinM + g.lateralMaxM) / 2
            reasons.append(g.quality == .measuredPlane ? .metricFromPlane : .roughMetricFromEstimatedPlane)
            let half = needs.corridorWidthM / 2
            if g.forwardM < 0 {
                relation = .outside
            } else if g.forwardM > maxRangeM {
                relation = .tooFar
            } else if g.lateralMaxM >= -half, g.lateralMinM <= half {
                relation = .inPath
            } else if g.lateralMaxM >= -(half + MobilityNeeds.edgeMarginM), g.lateralMinM <= half + MobilityNeeds.edgeMarginM {
                relation = .atEdge
            } else {
                relation = .outside
            }
        } else if let f = input.footprint, input.floorContact >= minFloorContact {
            geometry = .imageOnly
            reasons.append(.imageOnly)
            let x0 = min(f.left.x, f.right.x), x1 = max(f.left.x, f.right.x)
            let footY = max(f.left.y, f.right.y)
            let overlaps = { (band: ClosedRange<Double>) in x1 >= band.lowerBound && x0 <= band.upperBound }
            let minFoot = switch input.objectClass {
            case .door: imageMinFootYDoor
            case .person: imageMinFootYPerson
            default: imageMinFootY
            }
            if footY < minFoot {
                relation = .tooFar
            } else if overlaps(imageBand) {
                relation = .inPath
            } else if overlaps(imageEdgeBand) {
                relation = .atEdge
            } else {
                relation = .outside
            }
        } else {
            reasons.append(.notOnFloor)
        }
        if !input.trackingNormal { reasons.append(.trackingLimited) }

        // Cloud path relation refines only when there is no metric geometry (the phone's measurement wins).
        if let s = input.semantic {
            switch s.pathRelation {
            case .inWalkway: reasons.append(.cloudSaysInWalkway)
            case .atEdge: reasons.append(.cloudSaysAtEdge)
            case .away: reasons.append(.cloudSaysAwayFromWalkway)
            case .unclear: break
            }
            if geometry == .imageOnly || geometry == .none {
                switch (relation, s.pathRelation) {
                case (.unknown, .inWalkway), (.tooFar, .inWalkway): relation = .inPath
                case (.unknown, .atEdge): relation = .atEdge
                case (.unknown, .away), (.atEdge, .away): relation = .outside
                default: break
                }
            }
        }

        // Path first: the observed passage decides relevance when there is one (no "edge of the heading band" amber).
        if let pr = input.passageRelation {
            switch pr {
            case .inPassage: relation = .inPath; reasons.append(.inObservedPassage)
            case .endsPassage: relation = .inPath; reasons.append(.endsObservedPassage)
            case .outside: relation = .outside; reasons.append(.outsideObservedPassage)
            }
        }

        reasons.append(.clearanceNotMeasured)
        reasons.append(.directionFromCameraOnly)
        if !input.confirmed { reasons.append(.notYetConfirmed) }
        if input.objectClass == .unknownObject && input.semantic == nil { reasons.append(.unknownCategory) }

        // 2. State from relation + what the object is + the person's needs.
        let metric = geometry == .measuredPlane || geometry == .estimatedPlane
        let state: AssessmentState
        switch relation {
        case .inPath:
            reasons.insert(.inEstimatedPath, at: 0)
            if input.objectClass.isLevelChange || input.semantic?.impact == .levelChange {
                reasons.append(needs.stepFreeRequired ? .levelChangeNeedsStepFree : .levelChange)
                state = needs.stepFreeRequired && input.confirmed ? .observedObstruction : .potentialBarrier
            } else if input.objectClass == .person {
                reasons.append(.personMoving)
                state = .potentialBarrier
            } else if input.objectClass == .door {
                reasons.append(.doorAhead)
                state = .potentialBarrier
            } else if metric && input.confirmed && input.trackingNormal
                        && (input.objectClass != .unknownObject || input.semantic != nil) {
                // Red needs all of: floor contact measured against AR geometry, inside the corridor, seen over
                // several frames, tracking normal, and a known category (or the cloud corroborating an unknown one).
                state = .observedObstruction
            } else {
                state = .potentialBarrier
            }
        case .atEdge:
            reasons.insert(.atPathEdge, at: 0)
            if input.objectClass.isLevelChange { reasons.append(needs.stepFreeRequired ? .levelChangeNeedsStepFree : .levelChange) }
            state = .potentialBarrier
        case .outside:
            reasons.insert(.outsideEstimatedPath, at: 0)
            state = .outsideEstimatedPath
        case .tooFar:
            reasons.insert(.tooFarToMatter, at: 0)
            state = input.objectClass.isLevelChange && needs.stepFreeRequired ? .potentialBarrier : .outsideEstimatedPath
        case .unknown:
            state = .unknown
        }
        return Assessment(state: state, reasons: reasons, forwardM: forward, lateralM: lateral, geometry: geometry)
    }
}
