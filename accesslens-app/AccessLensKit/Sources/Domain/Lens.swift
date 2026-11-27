import Foundation

// Lens + capture models (Phase 02: P02-T08, T12, T15, T16, T19). Wire strings follow `@accesslens/contracts`
// (07 §4.6–§4.7, §5.2–§5.3). Every enum the server sends is open: unknown values never break decoding.

// MARK: - Feature registry (07 §5.2)

/// Feature type registry. `aiSuggestable` mirrors the "AI may suggest?" column.
public enum FeatureType: OpenEnum, CaseIterable {
    case entrance, stairs, step, threshold, ramp, curbRamp, raisedCurb, door, handrail, elevator, platformLift,
         escalator, passage, passageNarrowing, surface, obstruction, seating, accessibleRestroom, accessibleParking,
         routeCheck, placeSurvey
    case unknown(String)

    public static let allCases: [FeatureType] = known.map(\.0)

    private static let known: [(FeatureType, String)] = [
        (.entrance, "entrance"), (.stairs, "stairs"), (.step, "step"), (.threshold, "threshold"), (.ramp, "ramp"),
        (.curbRamp, "curb_ramp"), (.raisedCurb, "raised_curb"), (.door, "door"), (.handrail, "handrail"),
        (.elevator, "elevator"), (.platformLift, "platform_lift"), (.escalator, "escalator"), (.passage, "passage"),
        (.passageNarrowing, "passage_narrowing"), (.surface, "surface"), (.obstruction, "obstruction"),
        (.seating, "seating"), (.accessibleRestroom, "accessible_restroom"), (.accessibleParking, "accessible_parking"),
        (.routeCheck, "route_check"), (.placeSurvey, "place_survey"),
    ]

    public static func make(rawValue: String) -> FeatureType {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }

    /// Types a contributor can pick in the finding editor and in "Add feature" (`route_check` and `place_survey`
    /// are place-level statements made elsewhere).
    public static let pickable: [FeatureType] = allCases.filter { $0 != .routeCheck && $0 != .placeSurvey }

    /// Attribute keys that apply to this type (contracts `FEATURE_ATTRIBUTE_KEYS`).
    public var attributeKeys: Set<FindingAttributes.Key> {
        switch self {
        case .entrance: [.stepFreeRoute, .via]
        case .stairs: [.visibleStepCount, .allStepsVisible, .handrailLeft, .handrailRight]
        case .step: [.visibleStepCount]
        case .ramp: [.handrailLeft, .handrailRight]
        case .door: [.doorOperation]
        case .handrail: [.sides]
        case .elevator, .platformLift: [.status]
        case .surface: [.condition]
        case .obstruction: [.kind, .blocksPassage]
        case .accessibleRestroom: [.designated]
        case .routeCheck: [.clear]
        case .placeSurvey: [.levelCount, .accessibleRestroomAbsent, .seatingAbsent]
        default: []
        }
    }
}

public enum HandrailPresence: String, Codable, Hashable, Sendable, CaseIterable {
    case present, absent
    case notVisible = "not_visible"
}

public enum HandrailSides: String, Codable, Hashable, Sendable, CaseIterable {
    case left, right, both, unclear
}

public enum DoorOperation: String, Codable, Hashable, Sendable, CaseIterable {
    case automaticSliding = "automatic_sliding"
    case automaticSwing = "automatic_swing"
    case poweredButton = "powered_button"
    case manualSwing = "manual_swing"
    case manualSliding = "manual_sliding"
    case revolving
    case unclear
}

public enum SurfaceCondition: String, Codable, Hashable, Sendable, CaseIterable {
    case firmEven = "firm_even"
    case uneven, loose, damaged, wet, unclear
}

public enum ObstructionKind: String, Codable, Hashable, Sendable, CaseIterable {
    case bin, furniture, vehicle, construction, goods, other
}

public enum BlocksPassage: String, Codable, Hashable, Sendable, CaseIterable {
    case fully, partially, unclear
}

/// Human-only answer to "Is there a way in without steps at this entrance?" (`stepFreeRoute`).
public enum StepFreeRoute: String, Codable, Hashable, Sendable, CaseIterable {
    case yes, no
}

/// Human-only: how the step-free way in works (`via`).
public enum StepFreeVia: String, Codable, Hashable, Sendable, CaseIterable {
    case level, ramp
    case platformLift = "platform_lift"
    case elevator
}

public enum OperationalStatus: String, Codable, Hashable, Sendable, CaseIterable {
    case operational
    case outOfService = "out_of_service"
}

/// Feature attributes; `nil` always means "not determined" (07 §5.2). Human-only keys (`stepFreeRoute`, `via`,
/// `status`, `designated`, `clear`, place-survey keys) are never set by the AI.
public struct FindingAttributes: Codable, Hashable, Sendable {
    public enum Key: String, Hashable, Sendable, CaseIterable {
        case visibleStepCount, allStepsVisible, handrailLeft, handrailRight, sides, doorOperation, condition, kind,
             blocksPassage, stepFreeRoute, via, status, designated, clear, levelCount, accessibleRestroomAbsent,
             seatingAbsent

        /// Keys only a person may set (07 §5.2 "human only").
        public static let humanOnly: Set<Key> = [
            .stepFreeRoute, .via, .status, .designated, .clear, .levelCount, .accessibleRestroomAbsent, .seatingAbsent,
        ]
    }

    public var visibleStepCount: Int?
    public var allStepsVisible: Bool?
    public var handrailLeft: HandrailPresence?
    public var handrailRight: HandrailPresence?
    public var sides: HandrailSides?
    public var doorOperation: DoorOperation?
    public var condition: SurfaceCondition?
    public var kind: ObstructionKind?
    public var blocksPassage: BlocksPassage?
    public var stepFreeRoute: StepFreeRoute?
    public var via: StepFreeVia?
    public var status: OperationalStatus?
    /// `true` = `"yes"`.
    public var designated: Bool?
    /// `true` = `"yes"`.
    public var clear: Bool?
    public var levelCount: Int?
    public var accessibleRestroomAbsent: Bool?
    public var seatingAbsent: Bool?

    public init(
        visibleStepCount: Int? = nil, allStepsVisible: Bool? = nil,
        handrailLeft: HandrailPresence? = nil, handrailRight: HandrailPresence? = nil,
        sides: HandrailSides? = nil, doorOperation: DoorOperation? = nil, condition: SurfaceCondition? = nil,
        kind: ObstructionKind? = nil, blocksPassage: BlocksPassage? = nil,
        stepFreeRoute: StepFreeRoute? = nil, via: StepFreeVia? = nil, status: OperationalStatus? = nil,
        designated: Bool? = nil, clear: Bool? = nil, levelCount: Int? = nil,
        accessibleRestroomAbsent: Bool? = nil, seatingAbsent: Bool? = nil
    ) {
        self.visibleStepCount = visibleStepCount
        self.allStepsVisible = allStepsVisible
        self.handrailLeft = handrailLeft
        self.handrailRight = handrailRight
        self.sides = sides
        self.doorOperation = doorOperation
        self.condition = condition
        self.kind = kind
        self.blocksPassage = blocksPassage
        self.stepFreeRoute = stepFreeRoute
        self.via = via
        self.status = status
        self.designated = designated
        self.clear = clear
        self.levelCount = levelCount
        self.accessibleRestroomAbsent = accessibleRestroomAbsent
        self.seatingAbsent = seatingAbsent
    }

    public static let none = FindingAttributes()

    /// Keeps only the keys that apply to `type` (the server drops the others anyway).
    public func restricted(to type: FeatureType) -> FindingAttributes {
        let keys = type.attributeKeys
        var out = FindingAttributes()
        if keys.contains(.visibleStepCount) { out.visibleStepCount = visibleStepCount }
        if keys.contains(.allStepsVisible) { out.allStepsVisible = allStepsVisible }
        if keys.contains(.handrailLeft) { out.handrailLeft = handrailLeft }
        if keys.contains(.handrailRight) { out.handrailRight = handrailRight }
        if keys.contains(.sides) { out.sides = sides }
        if keys.contains(.doorOperation) { out.doorOperation = doorOperation }
        if keys.contains(.condition) { out.condition = condition }
        if keys.contains(.kind) { out.kind = kind }
        if keys.contains(.blocksPassage) { out.blocksPassage = blocksPassage }
        if keys.contains(.stepFreeRoute) { out.stepFreeRoute = stepFreeRoute }
        if keys.contains(.via) { out.via = via }
        if keys.contains(.status) { out.status = status }
        if keys.contains(.designated) { out.designated = designated }
        if keys.contains(.clear) { out.clear = clear }
        if keys.contains(.levelCount) { out.levelCount = levelCount }
        if keys.contains(.accessibleRestroomAbsent) { out.accessibleRestroomAbsent = accessibleRestroomAbsent }
        if keys.contains(.seatingAbsent) { out.seatingAbsent = seatingAbsent }
        return out
    }
}

// MARK: - Finding (observation)

public enum FindingVisibility: OpenEnum {
    case clearlyVisible, partiallyVisible, uncertain
    case unknown(String)

    private static let known: [(FindingVisibility, String)] = [
        (.clearlyVisible, "clearly_visible"), (.partiallyVisible, "partially_visible"), (.uncertain, "uncertain"),
    ]
    public static func make(rawValue: String) -> FindingVisibility { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// Why a suggestion may be incomplete (07 §5.3 `limitations`).
public enum FindingLimitation: OpenEnum {
    case partiallyOutOfFrame, occluded, lowLight, glareOrReflection, perspectiveDistortion, scaleNotDeterminable, farAway
    case unknown(String)

    private static let known: [(FindingLimitation, String)] = [
        (.partiallyOutOfFrame, "partially_out_of_frame"), (.occluded, "occluded"), (.lowLight, "low_light"),
        (.glareOrReflection, "glare_or_reflection"), (.perspectiveDistortion, "perspective_distortion"),
        (.scaleNotDeterminable, "scale_not_determinable"), (.farAway, "far_away"),
    ]
    public static func make(rawValue: String) -> FindingLimitation { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public enum ReviewState: OpenEnum {
    case suggested, confirmed, corrected, rejected
    case unknown(String)

    private static let known: [(ReviewState, String)] = [
        (.suggested, "suggested"), (.confirmed, "confirmed"), (.corrected, "corrected"), (.rejected, "rejected"),
    ]
    public static func make(rawValue: String) -> ReviewState { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }

    /// Confirmed or corrected by a person.
    public var isConfirmed: Bool { self == .confirmed || self == .corrected }
}

public enum PublicationState: OpenEnum {
    case `private`, published, hidden
    case unknown(String)

    private static let known: [(PublicationState, String)] = [(.private, "private"), (.published, "published"), (.hidden, "hidden")]
    public static func make(rawValue: String) -> PublicationState { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public enum FindingOrigin: OpenEnum {
    case aiSuggested, manual, venueDeclared, imported
    case unknown(String)

    private static let known: [(FindingOrigin, String)] = [
        (.aiSuggested, "ai_suggested"), (.manual, "manual"), (.venueDeclared, "venue_declared"), (.imported, "imported"),
    ]
    public static func make(rawValue: String) -> FindingOrigin { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// How an anchor or pin was placed (06 §4.5, contracts `PLACEMENT_METHODS`).
public enum AnchorPlacementMethod: OpenEnum {
    case autoDepth, autoRaycast, userTap, mapPin
    case unknown(String)

    private static let known: [(AnchorPlacementMethod, String)] = [
        (.autoDepth, "auto_depth"), (.autoRaycast, "auto_raycast"), (.userTap, "user_tap"), (.mapPin, "map_pin"),
    ]
    public static func make(rawValue: String) -> AnchorPlacementMethod { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// Normalised box `[x0, y0, x1, y1]` in the uploaded upright image (`normalized_oriented_image`, 06 §6).
public struct RegionBox: Codable, Hashable, Sendable {
    public var x0: Double
    public var y0: Double
    public var x1: Double
    public var y1: Double

    public init(x0: Double, y0: Double, x1: Double, y1: Double) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    /// Validates the API's `bbox` array (four values in 0…1 with x0 < x1, y0 < y1).
    public init?(bbox: [Double]) {
        guard bbox.count == 4, bbox.allSatisfy({ (0...1).contains($0) }), bbox[0] < bbox[2], bbox[1] < bbox[3] else { return nil }
        self.init(x0: bbox[0], y0: bbox[1], x1: bbox[2], y1: bbox[3])
    }

    public var bbox: [Double] { [x0, y0, x1, y1] }
    public var width: Double { x1 - x0 }
    public var height: Double { y1 - y0 }
}

/// One finding: an AI suggestion or a manual observation, private until published (07 §4.6–§4.7).
public struct Finding: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var featureType: FeatureType
    public var visibility: FindingVisibility?
    public var region: RegionBox?
    public var attributes: FindingAttributes
    public var limitations: [FindingLimitation]
    public var origin: FindingOrigin
    public var reviewState: ReviewState
    public var publicationState: PublicationState
    /// Fixture-provider output: always shown with "Recorded demo result" and never published to a real place.
    public var isFixture: Bool
    /// Server id of the scan frame (evidence keyframe), when known.
    public var evidenceFrameId: UUID?
    public var placeId: UUID?
    public var checkpointId: UUID?
    public var placementMethod: AnchorPlacementMethod?

    public init(
        id: UUID, featureType: FeatureType, visibility: FindingVisibility? = nil, region: RegionBox? = nil,
        attributes: FindingAttributes = .none, limitations: [FindingLimitation] = [], origin: FindingOrigin,
        reviewState: ReviewState, publicationState: PublicationState = .private, isFixture: Bool,
        evidenceFrameId: UUID? = nil, placeId: UUID? = nil, checkpointId: UUID? = nil,
        placementMethod: AnchorPlacementMethod? = nil
    ) {
        self.id = id
        self.featureType = featureType
        self.visibility = visibility
        self.region = region
        self.attributes = attributes
        self.limitations = limitations
        self.origin = origin
        self.reviewState = reviewState
        self.publicationState = publicationState
        self.isFixture = isFixture
        self.evidenceFrameId = evidenceFrameId
        self.placeId = placeId
        self.checkpointId = checkpointId
        self.placementMethod = placementMethod
    }

    /// Still an AI suggestion that a person has not confirmed: label "Suggestion".
    public var isUnconfirmedSuggestion: Bool { origin == .aiSuggested && !reviewState.isConfirmed && reviewState != .rejected }
}

// MARK: - Analysis

public enum AnalysisStatus: OpenEnum {
    case succeeded, invalidOutput, providerError, timeout, rejectedInput, budgetExceeded
    case unknown(String)

    private static let known: [(AnalysisStatus, String)] = [
        (.succeeded, "succeeded"), (.invalidOutput, "invalid_output"), (.providerError, "provider_error"),
        (.timeout, "timeout"), (.rejectedInput, "rejected_input"), (.budgetExceeded, "budget_exceeded"),
    ]
    public static func make(rawValue: String) -> AnalysisStatus { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public enum SceneQuality: OpenEnum {
    case good, dark, blurry, obstructed, notRelevant
    case unknown(String)

    private static let known: [(SceneQuality, String)] = [
        (.good, "good"), (.dark, "dark"), (.blurry, "blurry"), (.obstructed, "obstructed"), (.notRelevant, "not_relevant"),
    ]
    public static func make(rawValue: String) -> SceneQuality { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public enum AnalysisNotice: OpenEnum {
    case absenceNotDeterminable, aiSuggestionsNeedConfirmation, analysisDeclined, sceneTextIgnored
    case unknown(String)

    private static let known: [(AnalysisNotice, String)] = [
        (.absenceNotDeterminable, "ABSENCE_NOT_DETERMINABLE"), (.aiSuggestionsNeedConfirmation, "AI_SUGGESTIONS_NEED_CONFIRMATION"),
        (.analysisDeclined, "ANALYSIS_DECLINED"), (.sceneTextIgnored, "SCENE_TEXT_IGNORED"),
    ]
    public static func make(rawValue: String) -> AnalysisNotice { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// The AI provider configured on the server (`GET /v1/ready` → `aiProviderId`). The consent sheet names it.
public enum AIProvider: OpenEnum {
    case fixture, gemini, openai, anthropic
    case unknown(String)

    private static let known: [(AIProvider, String)] = [
        (.fixture, "fixture"), (.gemini, "gemini"), (.openai, "openai"), (.anthropic, "anthropic"),
    ]
    public static func make(rawValue: String) -> AIProvider { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }

    /// The fixture provider sends nothing to a third party and returns recorded demo results.
    public var isFixture: Bool { self == .fixture }
}

/// Result of `POST /v1/scans/{id}/frames` (07 §4.6).
public struct AnalysisResult: Codable, Hashable, Sendable {
    public var frameId: UUID
    public var analysisId: UUID
    public var status: AnalysisStatus
    public var provider: AIProvider
    public var model: String
    public var promptVersion: String
    /// Recorded demo result: label it everywhere.
    public var isFixture: Bool
    public var latencyMs: Int
    public var sceneType: String
    public var sceneQuality: SceneQuality
    public var findings: [Finding]
    /// Checklist features the model did not report. Never "absent": absence cannot be established from one image.
    public var notSeenInFrame: [FeatureType]
    public var notices: [AnalysisNotice]

    public init(
        frameId: UUID, analysisId: UUID, status: AnalysisStatus, provider: AIProvider, model: String,
        promptVersion: String, isFixture: Bool, latencyMs: Int, sceneType: String, sceneQuality: SceneQuality,
        findings: [Finding], notSeenInFrame: [FeatureType], notices: [AnalysisNotice]
    ) {
        self.frameId = frameId
        self.analysisId = analysisId
        self.status = status
        self.provider = provider
        self.model = model
        self.promptVersion = promptVersion
        self.isFixture = isFixture
        self.latencyMs = latencyMs
        self.sceneType = sceneType
        self.sceneQuality = sceneQuality
        self.findings = findings
        self.notSeenInFrame = notSeenInFrame
        self.notices = notices
    }
}

// MARK: - Scans and uploads

/// Device tier as sent to the backend (`lidar` / `ar` / `photo_only`).
public enum CaptureDeviceTier: String, Codable, Hashable, Sendable {
    case lidar, ar
    case photoOnly = "photo_only"
}

public struct NewScan: Hashable, Sendable {
    public var deviceTier: CaptureDeviceTier
    public var appVersion: String
    public var arSessionId: UUID?
    public var placeId: UUID?
    public var checkpointId: UUID?

    public init(deviceTier: CaptureDeviceTier, appVersion: String, arSessionId: UUID? = nil, placeId: UUID? = nil, checkpointId: UUID? = nil) {
        self.deviceTier = deviceTier
        self.appVersion = appVersion
        self.arSessionId = arSessionId
        self.placeId = placeId
        self.checkpointId = checkpointId
    }
}

public struct ScanHandle: Codable, Hashable, Sendable {
    public var id: UUID
    public var retentionUntil: Date

    public init(id: UUID, retentionUntil: Date) {
        self.id = id
        self.retentionUntil = retentionUntil
    }
}

/// Location with accuracy (metres).
public struct LocationFix: Codable, Hashable, Sendable {
    public var coordinate: Coordinate
    public var accuracyM: Double?

    public init(coordinate: Coordinate, accuracyM: Double?) {
        self.coordinate = coordinate
        self.accuracyM = accuracyM
    }
}

/// The `meta` part of a frame upload. AR fields are optional (photo mode sends only the image basics).
public struct FrameMetadata: Hashable, Sendable {
    public var clientFrameId: UUID
    public var capturedAt: Date
    /// `up` / `right` / `down` / `left`; photo mode uploads an upright image, so `up`.
    public var orientation: String
    public var imageWidth: Int
    public var imageHeight: Int
    public var sensorWidth: Int?
    public var sensorHeight: Int?
    public var cameraIntrinsics: [Double]?
    public var trackingState: String?
    public var hasSceneDepth: Bool?
    public var checkpointTypeHint: CheckpointType?
    public var deviceLocation: LocationFix?

    public init(
        clientFrameId: UUID, capturedAt: Date, orientation: String, imageWidth: Int, imageHeight: Int,
        sensorWidth: Int? = nil, sensorHeight: Int? = nil, cameraIntrinsics: [Double]? = nil,
        trackingState: String? = nil, hasSceneDepth: Bool? = nil, checkpointTypeHint: CheckpointType? = nil,
        deviceLocation: LocationFix? = nil
    ) {
        self.clientFrameId = clientFrameId
        self.capturedAt = capturedAt
        self.orientation = orientation
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.sensorWidth = sensorWidth
        self.sensorHeight = sensorHeight
        self.cameraIntrinsics = cameraIntrinsics
        self.trackingState = trackingState
        self.hasSceneDepth = hasSceneDepth
        self.checkpointTypeHint = checkpointTypeHint
        self.deviceLocation = deviceLocation
    }
}

public struct FrameUpload: Hashable, Sendable {
    /// Upright JPEG without metadata, long edge ≤ 1536 px.
    public var jpeg: Data
    public var meta: FrameMetadata

    public init(jpeg: Data, meta: FrameMetadata) {
        self.jpeg = jpeg
        self.meta = meta
    }
}

/// A keyframe stored with a scan (`GET /v1/scans/{id}` → `frames[]`).
public struct ScanFrame: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var clientFrameId: UUID
    public var mediaId: UUID
    public var capturedAt: Date
    public var imageWidth: Int
    public var imageHeight: Int
    /// Any analysis of this frame came from the fixture provider.
    public var isFixture: Bool

    public init(id: UUID, clientFrameId: UUID, mediaId: UUID, capturedAt: Date, imageWidth: Int, imageHeight: Int, isFixture: Bool) {
        self.id = id
        self.clientFrameId = clientFrameId
        self.mediaId = mediaId
        self.capturedAt = capturedAt
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.isFixture = isFixture
    }
}

public struct ScanDetail: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var placeId: UUID?
    public var checkpointId: UUID?
    public var status: String
    public var retentionUntil: Date
    public var frames: [ScanFrame]
    public var findings: [Finding]

    public init(id: UUID, placeId: UUID?, checkpointId: UUID?, status: String, retentionUntil: Date, frames: [ScanFrame], findings: [Finding]) {
        self.id = id
        self.placeId = placeId
        self.checkpointId = checkpointId
        self.status = status
        self.retentionUntil = retentionUntil
        self.frames = frames
        self.findings = findings
    }
}

/// `POST /v1/scans/{id}/observations` — a manual finding (origin `manual`).
public struct ManualFinding: Hashable, Sendable {
    public var featureType: FeatureType
    public var attributes: FindingAttributes
    public var evidenceFrameId: UUID?
    public var region: RegionBox?
    public var placeId: UUID?
    public var checkpointId: UUID?
    public var observedAt: Date

    public init(
        featureType: FeatureType, attributes: FindingAttributes = .none, evidenceFrameId: UUID? = nil,
        region: RegionBox? = nil, placeId: UUID? = nil, checkpointId: UUID? = nil, observedAt: Date = .now
    ) {
        self.featureType = featureType
        self.attributes = attributes
        self.evidenceFrameId = evidenceFrameId
        self.region = region
        self.placeId = placeId
        self.checkpointId = checkpointId
        self.observedAt = observedAt
    }
}

/// `PATCH /v1/observations/{id}`.
public struct ReviewRequest: Hashable, Sendable {
    public enum Action: String, Hashable, Sendable {
        case confirm, correct, reject
    }

    public var action: Action
    public var featureType: FeatureType?
    public var attributes: FindingAttributes?
    public var placeId: UUID?
    public var checkpointId: UUID?

    public init(action: Action, featureType: FeatureType? = nil, attributes: FindingAttributes? = nil, placeId: UUID? = nil, checkpointId: UUID? = nil) {
        self.action = action
        self.featureType = featureType
        self.attributes = attributes
        self.placeId = placeId
        self.checkpointId = checkpointId
    }

    public static let confirm = ReviewRequest(action: .confirm)
    public static let reject = ReviewRequest(action: .reject)
    public static func correct(_ type: FeatureType, _ attributes: FindingAttributes) -> ReviewRequest {
        ReviewRequest(action: .correct, featureType: type, attributes: attributes.restricted(to: type))
    }
}

/// `POST /v1/observations/{id}/anchors` (diagnostic placement record, 06 §4.5).
public struct AnchorPlacementRecord: Hashable, Sendable {
    public var observationId: UUID
    /// `ar_session` for Lens anchors.
    public var frameKind: String
    /// The AR session id.
    public var frameRef: String
    /// 4×4 column-major.
    public var transform: [Double]
    public var placementMethod: AnchorPlacementMethod
    public var trackingState: String?
    public var deviceModel: String?

    public init(
        observationId: UUID, frameKind: String = "ar_session", frameRef: String, transform: [Double],
        placementMethod: AnchorPlacementMethod, trackingState: String? = nil, deviceModel: String? = nil
    ) {
        self.observationId = observationId
        self.frameKind = frameKind
        self.frameRef = frameRef
        self.transform = transform
        self.placementMethod = placementMethod
        self.trackingState = trackingState
        self.deviceModel = deviceModel
    }
}

// MARK: - Publish

/// The three publication attestations (04 §5.7). The API only accepts all three as `true`.
public struct PublishAttestation: Hashable, Sendable {
    public var hadPermissionToCapture: Bool
    public var noIdentifiablePeople: Bool
    public var notASensitiveSpace: Bool

    public init(hadPermissionToCapture: Bool = false, noIdentifiablePeople: Bool = false, notASensitiveSpace: Bool = false) {
        self.hadPermissionToCapture = hadPermissionToCapture
        self.noIdentifiablePeople = noIdentifiablePeople
        self.notASensitiveSpace = notASensitiveSpace
    }

    public var isComplete: Bool { hadPermissionToCapture && noIdentifiablePeople && notASensitiveSpace }
}

public struct PublishRequest: Hashable, Sendable {
    public var scanId: UUID
    public var observationIds: [UUID]
    public var mediaIds: [UUID]
    public var placeId: UUID?
    public var checkpointId: UUID?
    public var attestation: PublishAttestation

    public init(scanId: UUID, observationIds: [UUID], mediaIds: [UUID], placeId: UUID?, checkpointId: UUID?, attestation: PublishAttestation) {
        self.scanId = scanId
        self.observationIds = observationIds
        self.mediaIds = mediaIds
        self.placeId = placeId
        self.checkpointId = checkpointId
        self.attestation = attestation
    }
}

public enum PublishSkipCode: OpenEnum {
    case notFound, notReviewed, rejected, alreadyPublished, noPlace, checkpointMismatch, fixtureData
    case unknown(String)

    private static let known: [(PublishSkipCode, String)] = [
        (.notFound, "not_found"), (.notReviewed, "not_reviewed"), (.rejected, "rejected"),
        (.alreadyPublished, "already_published"), (.noPlace, "no_place"), (.checkpointMismatch, "checkpoint_mismatch"),
        (.fixtureData, "fixture_data"),
    ]
    public static func make(rawValue: String) -> PublishSkipCode { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }
    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public struct PublishSkip: Codable, Hashable, Sendable {
    public var id: UUID
    public var code: PublishSkipCode

    public init(id: UUID, code: PublishSkipCode) {
        self.id = id
        self.code = code
    }
}

public struct PublishResult: Codable, Hashable, Sendable {
    public var published: [UUID]
    public var skipped: [PublishSkip]
    public var publishedMediaIds: [UUID]
    public var skippedMediaIds: [UUID]

    public init(published: [UUID], skipped: [PublishSkip], publishedMediaIds: [UUID] = [], skippedMediaIds: [UUID] = []) {
        self.published = published
        self.skipped = skipped
        self.publishedMediaIds = publishedMediaIds
        self.skippedMediaIds = skippedMediaIds
    }
}

// MARK: - Hand-off from Lens to the capture flow

/// What Lens hands to the save-to-place flow (through the app target; features never import each other).
public struct CaptureDraft: Hashable, Sendable, Identifiable {
    public var scanId: UUID
    /// Local keyframe JPEGs by `clientFrameId`, to preview which evidence photos become public.
    public var evidenceImages: [UUID: Data]
    /// The device fix taken in Lens, if any.
    public var location: LocationFix?

    public init(scanId: UUID, evidenceImages: [UUID: Data] = [:], location: LocationFix? = nil) {
        self.scanId = scanId
        self.evidenceImages = evidenceImages
        self.location = location
    }

    public var id: UUID { scanId }
}

// MARK: - Services

/// Lens: provider info, scans, analysis, review, manual entry, anchors and publish (07 §4.6–§4.7).
public protocol LensService: Sendable {
    /// The server's configured AI provider (`GET /v1/ready` → `aiProviderId`).
    func aiProvider() async throws -> AIProvider
    func createScan(_ scan: NewScan) async throws -> ScanHandle
    /// Synchronous analysis. Errors: `DomainError.server(code:)` with `analysis_timeout`, `analysis_invalid_output`,
    /// `analysis_provider_unavailable`, `analysis_budget_exceeded`, `analysis_in_progress`; `.rateLimited`.
    func analyze(scanId: UUID, frame: FrameUpload) async throws -> AnalysisResult
    func scan(id: UUID) async throws -> ScanDetail
    func addManualFinding(scanId: UUID, _ finding: ManualFinding) async throws -> Finding
    func review(findingId: UUID, _ request: ReviewRequest) async throws -> Finding
    func recordAnchor(_ record: AnchorPlacementRecord) async throws
    /// Guests get `DomainError.server(code: "forbidden")`.
    func publish(_ request: PublishRequest) async throws -> PublishResult
    /// Live 2.0: stateless live-frame semantic analysis (nothing stored). Default implementation in
    /// `LiveSemantic.swift` throws `analysis_provider_unavailable`.
    func analyzeLive(_ frame: LiveFrameUpload) async throws -> LiveSemanticResult
}

/// A place within the duplicate radius returned with `409 possible_duplicate`.
public struct DuplicateCandidate: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var category: PlaceCategory
    public var location: Coordinate
    public var distanceM: Double

    public init(id: UUID, name: String, category: PlaceCategory, location: Coordinate, distanceM: Double) {
        self.id = id
        self.name = name
        self.category = category
        self.location = location
        self.distanceM = distanceM
    }
}

public enum PinSource: String, Codable, Hashable, Sendable {
    case gpsCapture = "gps_capture"
    case mapPin = "map_pin"
}

/// `POST /v1/places` (ADR-021). Name and category are typed by the contributor; never MapKit names (ADR-011).
public struct NewPlace: Hashable, Sendable {
    public var name: String
    public var category: PlaceCategory
    public var location: Coordinate
    public var accuracyM: Double?
    public var source: PinSource
    /// Apple Maps Place ID only (stored as a reference).
    public var applePlaceID: String?
    public var confirmNotDuplicate: Bool

    public init(name: String, category: PlaceCategory, location: Coordinate, accuracyM: Double?, source: PinSource, applePlaceID: String? = nil, confirmNotDuplicate: Bool = false) {
        self.name = name
        self.category = category
        self.location = location
        self.accuracyM = accuracyM
        self.source = source
        self.applePlaceID = applePlaceID
        self.confirmNotDuplicate = confirmNotDuplicate
    }
}

/// `POST /v1/places/{id}/checkpoints` (Phase 04 endpoint).
public struct NewCheckpoint: Hashable, Sendable {
    public var type: CheckpointType
    public var name: String
    public var floorLevelIndex: Int?
    public var floorLabel: String?
    public var isPrimaryEntrance: Bool
    public var onMainRoute: Bool
    public var location: LocationFix?

    public init(type: CheckpointType, name: String, floorLevelIndex: Int?, floorLabel: String? = nil, isPrimaryEntrance: Bool = false, onMainRoute: Bool = true, location: LocationFix? = nil) {
        self.type = type
        self.name = name
        self.floorLevelIndex = floorLevelIndex
        self.floorLabel = floorLabel
        self.isPrimaryEntrance = isPrimaryEntrance
        self.onMainRoute = onMainRoute
        self.location = location
    }
}

public enum PlaceWriteError: Error, Equatable, Sendable {
    /// `409 possible_duplicate`: ask "Is it one of these?".
    case possibleDuplicate([DuplicateCandidate])
    /// The server does not offer checkpoint creation yet (404/405/501 on the route).
    case checkpointCreationUnavailable
}

/// Save-to-place writes and the contributor upgrade (07 §4.1, §4.3, §4.5; ADR-021).
public protocol CaptureService: Sendable {
    /// Fresh `GET /v1/me` (not cached): the role decides Publish vs. Saved privately.
    func currentUser() async throws -> CurrentUser
    func redeemInvite(code: String, displayHandle: String) async throws -> CurrentUser
    func nearbyPlaces(in area: BoundingBox) async throws -> [PlaceSummary]
    func place(id: UUID) async throws -> PlaceDetail
    /// Throws `PlaceWriteError.possibleDuplicate`, or `DomainError.server(code: "forbidden")` for guests.
    func createPlace(_ place: NewPlace) async throws -> PlaceDetail
    /// Throws `PlaceWriteError.checkpointCreationUnavailable` when the server lacks the endpoint.
    func createCheckpoint(placeId: UUID, _ checkpoint: NewCheckpoint) async throws -> Checkpoint
}

extension DomainError {
    /// The server refused the action for this role (`403 forbidden`), e.g. a guest publishing.
    public var isForbidden: Bool {
        if case .server(let code, _, _) = self { return code == "forbidden" }
        return false
    }

    /// The RFC 9457 problem code, when the server sent one.
    public var problemCode: String? {
        switch self {
        case .server(let code, _, _): code
        case .rateLimited: "rate_limited"
        case .notFound: "not_found"
        case .unauthorized: "unauthorized"
        default: nil
        }
    }
}
