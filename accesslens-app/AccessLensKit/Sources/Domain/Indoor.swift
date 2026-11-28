import Foundation

// Indoor platform (docs/indoor-platform/04; contracts `indoor.ts`): AccessGraph published versions, AccessPath routes
// and AccessCommunity barrier reports.
//
// - Geometry is always `schematic`: nodes have no venue coordinates. Clients must never draw them to scale or as a map.
// - Routes are deterministic and evaluated server-side against the newest published graph, published evidence and
//   current reports. The profile is a request body only (ADR-014).
// - Reports are time-sensitive conditions. `reported` is an unconfirmed alert, not a fact; `stale` means "past its
//   recheck time — status unknown", never "resolved".
//
// The types decode the API JSON directly (coding keys follow the contract) and every server enum is open, so a value
// added on the server never breaks an older app.

// MARK: - Enums

/// How a connection length was obtained (`CONNECTION_LENGTH_METHODS`).
public enum ConnectionLengthMethod: OpenEnum {
    case tapeMeasure, laserMeasure, measuringWheel, pacedEstimate
    case unknown(String)

    private static let known: [(ConnectionLengthMethod, String)] = [
        (.tapeMeasure, "tape_measure"), (.laserMeasure, "laser_measure"), (.measuringWheel, "measuring_wheel"),
        (.pacedEstimate, "paced_estimate"),
    ]

    public static func make(rawValue: String) -> ConnectionLengthMethod { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `RouteStatus`.
public enum RouteStatus: OpenEnum {
    case verifiedRoute, routeWithUnknowns, noCompatibleRoute, notConnected, sameCheckpoint
    case unknown(String)

    private static let known: [(RouteStatus, String)] = [
        (.verifiedRoute, "verified_route"), (.routeWithUnknowns, "route_with_unknowns"),
        (.noCompatibleRoute, "no_compatible_route"), (.notConnected, "not_connected"), (.sameCheckpoint, "same_checkpoint"),
    ]

    public static func make(rawValue: String) -> RouteStatus { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `RouteFactor` (also the `RouteAppliedConstraint.factor` subset).
public enum RouteFactor: OpenEnum {
    case steps, rampSlope, clearWidth, elevator, obstruction, surface, threshold, connection, report, entrance
    case unknown(String)

    private static let known: [(RouteFactor, String)] = [
        (.steps, "steps"), (.rampSlope, "ramp_slope"), (.clearWidth, "clear_width"), (.elevator, "elevator"),
        (.obstruction, "obstruction"), (.surface, "surface"), (.threshold, "threshold"), (.connection, "connection"),
        (.report, "report"), (.entrance, "entrance"),
    ]

    public static func make(rawValue: String) -> RouteFactor { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `RouteAssessment.state`. The wire value `unknown` (condition not verified) is `.unverified`.
public enum RouteAssessmentState: OpenEnum {
    case satisfied, conflict, unverified, caveat
    case unknown(String)

    private static let known: [(RouteAssessmentState, String)] = [
        (.satisfied, "satisfied"), (.conflict, "conflict"), (.unverified, "unknown"), (.caveat, "caveat"),
    ]

    public static func make(rawValue: String) -> RouteAssessmentState { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `RouteAssessment.severity`: `blocking` applies to everyone (closures, unknown connection type); the others are the
/// profile importance.
public enum RouteAssessmentSeverity: OpenEnum {
    case blocking, critical, important, preferred, info
    case unknown(String)

    private static let known: [(RouteAssessmentSeverity, String)] = [
        (.blocking, "blocking"), (.critical, "critical"), (.important, "important"), (.preferred, "preferred"), (.info, "info"),
    ]

    public static func make(rawValue: String) -> RouteAssessmentSeverity { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// What an assessment is about.
public enum RouteAssessmentSubject: OpenEnum {
    case connection, checkpoint
    case unknown(String)

    public static func make(rawValue: String) -> RouteAssessmentSubject {
        switch rawValue {
        case "connection": .connection
        case "checkpoint": .checkpoint
        default: .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .connection: "connection"
        case .checkpoint: "checkpoint"
        case .unknown(let raw): raw
        }
    }
}

/// Unit of an assessment or constraint value.
public enum RouteUnit: OpenEnum {
    case count, percent, cm
    case unknown(String)

    public static func make(rawValue: String) -> RouteUnit {
        switch rawValue {
        case "count": .count
        case "percent": .percent
        case "cm": .cm
        default: .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .count: "count"
        case .percent: "percent"
        case .cm: "cm"
        case .unknown(let raw): raw
        }
    }
}

/// `RouteReason` — a code list that grows with the engine, so it is an open string with named constants.
public struct RouteReason: OpenEnum, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static func make(rawValue: String) -> RouteReason { RouteReason(rawValue) }
    public var description: String { rawValue }

    public static let stairsNotStepFree = RouteReason("STAIRS_NOT_STEP_FREE")
    public static let escalatorNotStepFree = RouteReason("ESCALATOR_NOT_STEP_FREE")
    public static let stepsExceedLimit = RouteReason("STEPS_EXCEED_LIMIT")
    public static let stepsWithinLimit = RouteReason("STEPS_WITHIN_LIMIT")
    public static let stepCountUnknown = RouteReason("STEP_COUNT_UNKNOWN")
    public static let entranceNotStepFree = RouteReason("ENTRANCE_NOT_STEP_FREE")
    public static let entranceStepFree = RouteReason("ENTRANCE_STEP_FREE")
    public static let rampTooSteep = RouteReason("RAMP_TOO_STEEP")
    public static let rampSlopeWithinLimit = RouteReason("RAMP_SLOPE_WITHIN_LIMIT")
    public static let rampSlopeUnknown = RouteReason("RAMP_SLOPE_UNKNOWN")
    public static let widthBelowMinimum = RouteReason("WIDTH_BELOW_MINIMUM")
    public static let widthWithinLimit = RouteReason("WIDTH_WITHIN_LIMIT")
    public static let widthUnknown = RouteReason("WIDTH_UNKNOWN")
    public static let elevatorOutOfService = RouteReason("ELEVATOR_OUT_OF_SERVICE")
    public static let elevatorInService = RouteReason("ELEVATOR_IN_SERVICE")
    public static let elevatorStatusNotRecentlyConfirmed = RouteReason("ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED")
    public static let obstructionBlocksPassage = RouteReason("OBSTRUCTION_BLOCKS_PASSAGE")
    public static let obstructionReported = RouteReason("OBSTRUCTION_REPORTED")
    public static let surfaceIssue = RouteReason("SURFACE_ISSUE")
    public static let surfaceConfirmed = RouteReason("SURFACE_CONFIRMED")
    public static let surfaceUnknown = RouteReason("SURFACE_UNKNOWN")
    public static let thresholdPresent = RouteReason("THRESHOLD_PRESENT")
    public static let connectionModeUnknown = RouteReason("CONNECTION_MODE_UNKNOWN")
    public static let reportConfirmedClosure = RouteReason("REPORT_CONFIRMED_CLOSURE")
    public static let reportConfirmedCondition = RouteReason("REPORT_CONFIRMED_CONDITION")
    public static let reportUnconfirmed = RouteReason("REPORT_UNCONFIRMED")
    public static let reportStale = RouteReason("REPORT_STALE")
}

/// `RouteUnknownDetail`: why a condition is unknown.
public struct RouteUnknownDetail: OpenEnum, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static func make(rawValue: String) -> RouteUnknownDetail { RouteUnknownDetail(rawValue) }
    public var description: String { rawValue }

    public static let noMeasurement = RouteUnknownDetail("NO_MEASUREMENT")
    public static let methodNotAccepted = RouteUnknownDetail("METHOD_NOT_ACCEPTED")
    public static let evidenceStale = RouteUnknownDetail("EVIDENCE_STALE")
    public static let measurementBorderline = RouteUnknownDetail("MEASUREMENT_BORDERLINE")
    public static let conflictingMeasurements = RouteUnknownDetail("CONFLICTING_MEASUREMENTS")
    public static let conflictingEvidence = RouteUnknownDetail("CONFLICTING_EVIDENCE")
}

/// `RoutePlan.kind`. The wire value `with_unknowns` is `.withUnknowns`.
public enum RoutePlanKind: OpenEnum {
    case verified, withUnknowns
    case unknown(String)

    public static func make(rawValue: String) -> RoutePlanKind {
        switch rawValue {
        case "verified": .verified
        case "with_unknowns": .withUnknowns
        default: .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .verified: "verified"
        case .withUnknowns: "with_unknowns"
        case .unknown(let raw): raw
        }
    }
}

/// `BarrierReportCategory`.
public enum BarrierReportCategory: OpenEnum, CaseIterable {
    case elevatorOutOfService, blockedPath, closedEntrance, closedDoor, temporaryObstruction, construction, surfaceHazard, other
    case unknown(String)

    public static let allCases: [BarrierReportCategory] = known.map(\.0)

    private static let known: [(BarrierReportCategory, String)] = [
        (.elevatorOutOfService, "elevator_out_of_service"), (.blockedPath, "blocked_path"),
        (.closedEntrance, "closed_entrance"), (.closedDoor, "closed_door"),
        (.temporaryObstruction, "temporary_obstruction"), (.construction, "construction"),
        (.surfaceHazard, "surface_hazard"), (.other, "other"),
    ]

    public static func make(rawValue: String) -> BarrierReportCategory { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `BarrierReportState` as shown to clients. `stale` = open but past its recheck time: status unknown, **not** resolved.
public enum BarrierReportState: OpenEnum {
    case reported, confirmed, stale, resolved, rejected
    case unknown(String)

    private static let known: [(BarrierReportState, String)] = [
        (.reported, "reported"), (.confirmed, "confirmed"), (.stale, "stale"), (.resolved, "resolved"), (.rejected, "rejected"),
    ]

    public static func make(rawValue: String) -> BarrierReportState { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }

    /// Still a current condition (or one whose status is unknown). Resolved and rejected reports are closed.
    public var isOpen: Bool {
        switch self {
        case .reported, .confirmed, .stale, .unknown: true
        case .resolved, .rejected: false
        }
    }
}

/// `ReviewReportRequest.action` (contributors only).
public enum BarrierReportReviewAction: String, CaseIterable, Hashable, Sendable {
    case confirm, resolve, reject
}

// MARK: - Graph

/// `IndoorGraphNode`: a checkpoint of the published graph. No coordinates by design (schematic geometry).
public struct IndoorNode: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var type: CheckpointType
    public var name: String
    public var floorID: UUID?
    /// 0 = main entrance level, negative = below; nil when the checkpoint has no floor.
    public var floorLevel: Int?
    public var floorLabel: String?
    public var isPrimaryEntrance: Bool

    public init(
        id: UUID, type: CheckpointType, name: String, floorID: UUID? = nil, floorLevel: Int? = nil, floorLabel: String? = nil,
        isPrimaryEntrance: Bool = false
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.floorID = floorID
        self.floorLevel = floorLevel
        self.floorLabel = floorLabel
        self.isPrimaryEntrance = isPrimaryEntrance
    }

    private enum CodingKeys: String, CodingKey {
        case id = "checkpointId", type, name, floorID = "floorId", floorLevel, floorLabel, isPrimaryEntrance
    }
}

/// `IndoorGraphEdge`: how two checkpoints are linked. A link never says the way is usable for someone.
public struct IndoorEdge: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var fromCheckpointID: UUID
    public var toCheckpointID: UUID
    public var mode: ConnectionMode
    public var isBidirectional: Bool
    /// Recorded length; nil when nobody recorded one (never estimated from images).
    public var lengthM: Double?
    public var lengthMethod: ConnectionLengthMethod?

    public init(
        id: UUID, fromCheckpointID: UUID, toCheckpointID: UUID, mode: ConnectionMode, isBidirectional: Bool = true,
        lengthM: Double? = nil, lengthMethod: ConnectionLengthMethod? = nil
    ) {
        self.id = id
        self.fromCheckpointID = fromCheckpointID
        self.toCheckpointID = toCheckpointID
        self.mode = mode
        self.isBidirectional = isBidirectional
        self.lengthM = lengthM
        self.lengthMethod = lengthMethod
    }

    private enum CodingKeys: String, CodingKey {
        case id = "connectionId", fromCheckpointID = "fromCheckpointId", toCheckpointID = "toCheckpointId", mode,
             isBidirectional, lengthM, lengthMethod
    }

    /// Whether the edge can be followed from `a` to `b` (one-way links only from → to).
    public func leads(from a: UUID, to b: UUID) -> Bool {
        (fromCheckpointID == a && toCheckpointID == b) || (isBidirectional && fromCheckpointID == b && toCheckpointID == a)
    }
}

/// `IndoorGraphCoverage`: how much of the place is mapped.
public struct IndoorGraphCoverage: Codable, Hashable, Sendable {
    public var checkpoints: Int
    public var connections: Int
    /// Checkpoints with no connection at all: routing cannot reach them.
    public var isolatedCheckpoints: Int
    public var unknownModeConnections: Int
    public var connectionsWithEvidence: Int
    public var floors: Int

    public init(checkpoints: Int, connections: Int, isolatedCheckpoints: Int = 0, unknownModeConnections: Int = 0,
                connectionsWithEvidence: Int = 0, floors: Int = 0) {
        self.checkpoints = checkpoints
        self.connections = connections
        self.isolatedCheckpoints = isolatedCheckpoints
        self.unknownModeConnections = unknownModeConnections
        self.connectionsWithEvidence = connectionsWithEvidence
        self.floors = floors
    }
}

/// Checkpoints of one floor, in graph order (for floor-grouped pickers and schematics).
public struct IndoorFloorGroup: Hashable, Sendable, Identifiable {
    /// nil for checkpoints without a floor.
    public var level: Int?
    public var label: String?
    public var nodes: [IndoorNode]

    public var id: String { level.map(String.init) ?? "none" }
}

/// `IndoorGraph`: the newest published graph version of a place.
public struct IndoorGraph: Codable, Hashable, Sendable {
    public var placeID: UUID
    public var graphVersionID: UUID
    public var version: Int
    public var publishedAt: Date
    public var note: String?
    /// Always `schematic` today.
    public var geometry: String
    public var nodes: [IndoorNode]
    public var edges: [IndoorEdge]
    public var coverage: IndoorGraphCoverage
    public var isFixture: Bool

    public init(
        placeID: UUID, graphVersionID: UUID, version: Int, publishedAt: Date, note: String? = nil, geometry: String = "schematic",
        nodes: [IndoorNode], edges: [IndoorEdge], coverage: IndoorGraphCoverage, isFixture: Bool
    ) {
        self.placeID = placeID
        self.graphVersionID = graphVersionID
        self.version = version
        self.publishedAt = publishedAt
        self.note = note
        self.geometry = geometry
        self.nodes = nodes
        self.edges = edges
        self.coverage = coverage
        self.isFixture = isFixture
    }

    private enum CodingKeys: String, CodingKey {
        case placeID = "placeId", graphVersionID = "graphVersionId", version, publishedAt, note, geometry, nodes, edges,
             coverage, isFixture
    }

    public func node(_ id: UUID) -> IndoorNode? { nodes.first { $0.id == id } }
    public func edge(_ id: UUID) -> IndoorEdge? { edges.first { $0.id == id } }

    /// Nodes grouped by floor: highest level first (upper floors above lower ones), checkpoints without a floor last.
    public var floorGroups: [IndoorFloorGroup] {
        var order: [Int?] = []
        var groups: [Int?: [IndoorNode]] = [:]
        for node in nodes {
            if groups[node.floorLevel] == nil { order.append(node.floorLevel) }
            groups[node.floorLevel, default: []].append(node)
        }
        let sorted = order.sorted { a, b in
            switch (a, b) {
            case let (a?, b?): a > b
            case (.some, .none): true
            default: false
            }
        }
        return sorted.map { level in
            let nodes = groups[level] ?? []
            return IndoorFloorGroup(level: level, label: nodes.compactMap(\.floorLabel).first, nodes: nodes)
        }
    }

    /// Whether routing has anything to work with: at least two checkpoints and one connection.
    public var isRoutable: Bool { nodes.count >= 2 && !edges.isEmpty }
}

// MARK: - Routes

/// A number or a text value of an assessment (`value: number | string | null`).
public enum RouteAssessmentValue: Codable, Hashable, Sendable {
    case number(Double)
    case text(String)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let n): try container.encode(n)
        case .text(let s): try container.encode(s)
        }
    }

    public var number: Double? { if case .number(let n) = self { n } else { nil } }
}

/// `RouteAssessment`: one condition on a step, judged against the profile (or against everyone for `blocking`).
public struct RouteAssessment: Codable, Hashable, Sendable {
    public var subject: RouteAssessmentSubject
    public var subjectID: UUID
    public var factor: RouteFactor
    public var state: RouteAssessmentState
    public var severity: RouteAssessmentSeverity
    public var requirementID: RequirementID?
    public var reason: RouteReason
    public var detail: RouteUnknownDetail?
    public var value: RouteAssessmentValue?
    public var limit: Double?
    public var unit: RouteUnit?
    public var observationIDs: [UUID]
    public var measurementIDs: [UUID]
    public var reportIDs: [UUID]

    public init(
        subject: RouteAssessmentSubject = .connection, subjectID: UUID, factor: RouteFactor, state: RouteAssessmentState,
        severity: RouteAssessmentSeverity, requirementID: RequirementID? = nil, reason: RouteReason, detail: RouteUnknownDetail? = nil,
        value: RouteAssessmentValue? = nil, limit: Double? = nil, unit: RouteUnit? = nil, observationIDs: [UUID] = [],
        measurementIDs: [UUID] = [], reportIDs: [UUID] = []
    ) {
        self.subject = subject
        self.subjectID = subjectID
        self.factor = factor
        self.state = state
        self.severity = severity
        self.requirementID = requirementID
        self.reason = reason
        self.detail = detail
        self.value = value
        self.limit = limit
        self.unit = unit
        self.observationIDs = observationIDs
        self.measurementIDs = measurementIDs
        self.reportIDs = reportIDs
    }

    private enum CodingKeys: String, CodingKey {
        case subject, subjectID = "subjectId", factor, state, severity, requirementID = "requirementId", reason, detail, value,
             limit, unit, observationIDs = "observationIds", measurementIDs = "measurementIds", reportIDs = "reportIds"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        subject = try c.decode(RouteAssessmentSubject.self, forKey: .subject)
        subjectID = try c.decode(UUID.self, forKey: .subjectID)
        factor = try c.decode(RouteFactor.self, forKey: .factor)
        state = try c.decode(RouteAssessmentState.self, forKey: .state)
        severity = try c.decode(RouteAssessmentSeverity.self, forKey: .severity)
        requirementID = try c.decodeIfPresent(RequirementID.self, forKey: .requirementID)
        reason = try c.decode(RouteReason.self, forKey: .reason)
        detail = try c.decodeIfPresent(RouteUnknownDetail.self, forKey: .detail)
        value = try c.decodeIfPresent(RouteAssessmentValue.self, forKey: .value)
        limit = try c.decodeIfPresent(Double.self, forKey: .limit)
        unit = try c.decodeIfPresent(RouteUnit.self, forKey: .unit)
        observationIDs = try c.decodeIfPresent([UUID].self, forKey: .observationIDs) ?? []
        measurementIDs = try c.decodeIfPresent([UUID].self, forKey: .measurementIDs) ?? []
        reportIDs = try c.decodeIfPresent([UUID].self, forKey: .reportIDs) ?? []
    }
}

/// `RouteStep`: a checkpoint of the route and the connection it is reached by (nil for the start).
public struct RouteStep: Codable, Hashable, Sendable, Identifiable {
    public struct Via: Codable, Hashable, Sendable {
        public var connectionID: UUID
        public var fromCheckpointID: UUID
        public var mode: ConnectionMode
        /// The connection was recorded the other way round (it is bidirectional).
        public var reversed: Bool

        public init(connectionID: UUID, fromCheckpointID: UUID, mode: ConnectionMode, reversed: Bool = false) {
            self.connectionID = connectionID
            self.fromCheckpointID = fromCheckpointID
            self.mode = mode
            self.reversed = reversed
        }

        private enum CodingKeys: String, CodingKey {
            case connectionID = "connectionId", fromCheckpointID = "fromCheckpointId", mode, reversed
        }
    }

    /// 1-based.
    public var position: Int
    public var checkpointID: UUID
    public var via: Via?
    public var assessments: [RouteAssessment]

    public var id: Int { position }

    public init(position: Int, checkpointID: UUID, via: Via? = nil, assessments: [RouteAssessment] = []) {
        self.position = position
        self.checkpointID = checkpointID
        self.via = via
        self.assessments = assessments
    }

    private enum CodingKeys: String, CodingKey {
        case position, checkpointID = "checkpointId", via, assessments
    }
}

/// `RoutePlan`.
public struct RoutePlan: Codable, Hashable, Sendable {
    public var kind: RoutePlanKind
    public var steps: [RouteStep]
    public var hops: Int
    public var floorChanges: Int
    /// Only when every connection has a recorded length; never estimated.
    public var lengthM: Double?
    public var unknownCount: Int
    public var mismatchCount: Int

    public init(kind: RoutePlanKind, steps: [RouteStep], hops: Int? = nil, floorChanges: Int = 0, lengthM: Double? = nil,
                unknownCount: Int = 0, mismatchCount: Int = 0) {
        self.kind = kind
        self.steps = steps
        self.hops = hops ?? max(steps.count - 1, 0)
        self.floorChanges = floorChanges
        self.lengthM = lengthM
        self.unknownCount = unknownCount
        self.mismatchCount = mismatchCount
    }
}

/// `RouteAppliedConstraint`: a profile setting the route was checked against.
public struct RouteAppliedConstraint: Codable, Hashable, Sendable {
    public var factor: RouteFactor
    public var requirementID: RequirementID
    /// nil for an importance this app does not know.
    public var importance: Importance?
    public var limit: Double?
    public var unit: RouteUnit?

    public init(factor: RouteFactor, requirementID: RequirementID, importance: Importance?, limit: Double? = nil, unit: RouteUnit? = nil) {
        self.factor = factor
        self.requirementID = requirementID
        self.importance = importance
        self.limit = limit
        self.unit = unit
    }

    private enum CodingKeys: String, CodingKey { case factor, requirementID = "requirementId", importance, limit, unit }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        factor = try c.decode(RouteFactor.self, forKey: .factor)
        requirementID = try c.decode(RequirementID.self, forKey: .requirementID)
        importance = (try c.decodeIfPresent(String.self, forKey: .importance)).flatMap(Importance.init(rawValue:))
        limit = try c.decodeIfPresent(Double.self, forKey: .limit)
        unit = try c.decodeIfPresent(RouteUnit.self, forKey: .unit)
    }
}

/// The first stop of the newest published tour taken at a checkpoint (journey preview).
public struct RouteTourStop: Codable, Hashable, Sendable {
    public var tourID: UUID
    public var nodeID: UUID

    public init(tourID: UUID, nodeID: UUID) {
        self.tourID = tourID
        self.nodeID = nodeID
    }

    private enum CodingKeys: String, CodingKey { case tourID = "tourId", nodeID = "nodeId" }
}

/// `RouteCheckpointRef`: a checkpoint mentioned in a route response.
public struct RouteCheckpointRef: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var type: CheckpointType
    public var floorLevel: Int?
    public var floorLabel: String?
    public var tourStop: RouteTourStop?

    public init(id: UUID, name: String, type: CheckpointType, floorLevel: Int? = nil, floorLabel: String? = nil, tourStop: RouteTourStop? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.floorLevel = floorLevel
        self.floorLabel = floorLabel
        self.tourStop = tourStop
    }

    private enum CodingKeys: String, CodingKey { case id = "checkpointId", name, type, floorLevel, floorLabel, tourStop }
}

/// `RouteResponse`.
public struct RouteResult: Codable, Hashable, Sendable {
    public var placeID: UUID
    public var isFixture: Bool
    public var graphVersionID: UUID
    public var graphVersion: Int
    /// Compare with `BarrierReportList.revision` to know when to re-plan.
    public var reportsRevision: String
    public var status: RouteStatus
    public var route: RoutePlan?
    /// With `verifiedRoute` only: fewer hops but unverified conditions — shown separately, never merged.
    public var alternative: RoutePlan?
    /// With `noCompatibleRoute`: what excludes the shortest mapped path.
    public var blockers: [RouteAssessment]
    /// Shortest mapped path ignoring the profile — explanation only, never instructions.
    public var blockedPath: [UUID]?
    public var constraints: [RouteAppliedConstraint]
    public var checkpoints: [RouteCheckpointRef]
    public var routeEngineVersion: String
    public var catalogVersion: String
    public var asOf: Date

    public init(
        placeID: UUID, isFixture: Bool, graphVersionID: UUID, graphVersion: Int, reportsRevision: String, status: RouteStatus,
        route: RoutePlan? = nil, alternative: RoutePlan? = nil, blockers: [RouteAssessment] = [], blockedPath: [UUID]? = nil,
        constraints: [RouteAppliedConstraint] = [], checkpoints: [RouteCheckpointRef] = [], routeEngineVersion: String = "fixture",
        catalogVersion: String = RequirementCatalog.version, asOf: Date
    ) {
        self.placeID = placeID
        self.isFixture = isFixture
        self.graphVersionID = graphVersionID
        self.graphVersion = graphVersion
        self.reportsRevision = reportsRevision
        self.status = status
        self.route = route
        self.alternative = alternative
        self.blockers = blockers
        self.blockedPath = blockedPath
        self.constraints = constraints
        self.checkpoints = checkpoints
        self.routeEngineVersion = routeEngineVersion
        self.catalogVersion = catalogVersion
        self.asOf = asOf
    }

    private enum CodingKeys: String, CodingKey {
        case placeID = "placeId", isFixture, graphVersionID = "graphVersionId", graphVersion, reportsRevision, status, route,
             alternative, blockers, blockedPath, constraints, checkpoints, routeEngineVersion, catalogVersion, asOf
    }

    public func checkpoint(_ id: UUID) -> RouteCheckpointRef? { checkpoints.first { $0.id == id } }
}

// MARK: - Reports

/// `BarrierReport`: a temporary condition reported on a checkpoint or a connection.
public struct BarrierReport: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var placeID: UUID
    /// Exactly one of `checkpointID` / `connectionID`.
    public var checkpointID: UUID?
    public var connectionID: UUID?
    public var category: BarrierReportCategory
    public var state: BarrierReportState
    /// Demo/rehearsal report — never a real condition; always labelled.
    public var isTest: Bool
    /// Shown only to contributors and the reporter (may contain personal details).
    public var note: String?
    public var reportedAt: Date
    public var confirmedAt: Date?
    public var resolvedAt: Date?
    public var recheckAfter: Date
    public var updatedAt: Date
    public var corroborations: Int
    public var reportedByMe: Bool

    public init(
        id: UUID, placeID: UUID, checkpointID: UUID? = nil, connectionID: UUID? = nil, category: BarrierReportCategory,
        state: BarrierReportState, isTest: Bool, note: String? = nil, reportedAt: Date, confirmedAt: Date? = nil, resolvedAt: Date? = nil,
        recheckAfter: Date, updatedAt: Date? = nil, corroborations: Int = 0, reportedByMe: Bool = false
    ) {
        self.id = id
        self.placeID = placeID
        self.checkpointID = checkpointID
        self.connectionID = connectionID
        self.category = category
        self.state = state
        self.isTest = isTest
        self.note = note
        self.reportedAt = reportedAt
        self.confirmedAt = confirmedAt
        self.resolvedAt = resolvedAt
        self.recheckAfter = recheckAfter
        self.updatedAt = updatedAt ?? reportedAt
        self.corroborations = corroborations
        self.reportedByMe = reportedByMe
    }

    private enum CodingKeys: String, CodingKey {
        case id, placeID = "placeId", checkpointID = "checkpointId", connectionID = "connectionId", category, state, isTest, note,
             reportedAt, confirmedAt, resolvedAt, recheckAfter, updatedAt, corroborations, reportedByMe
    }

    public var target: BarrierReportTarget? {
        if let checkpointID { return .checkpoint(checkpointID) }
        if let connectionID { return .connection(connectionID) }
        return nil
    }
}

/// `BarrierReportList`: poll and compare `revision`.
public struct BarrierReportList: Codable, Hashable, Sendable {
    public var items: [BarrierReport]
    public var revision: String
    public var asOf: Date

    public init(items: [BarrierReport], revision: String, asOf: Date) {
        self.items = items
        self.revision = revision
        self.asOf = asOf
    }

    /// Reports that are still current (open or status unknown).
    public var openItems: [BarrierReport] { items.filter(\.state.isOpen) }
}

/// Where a report is: exactly one checkpoint or one connection.
public enum BarrierReportTarget: Hashable, Sendable {
    case checkpoint(UUID)
    case connection(UUID)
}

/// `CreateReportRequest`.
public struct NewBarrierReport: Hashable, Sendable {
    public static let noteMaxLength = 280

    public var target: BarrierReportTarget
    public var category: BarrierReportCategory
    public var note: String?
    public var isTest: Bool

    public init(target: BarrierReportTarget, category: BarrierReportCategory, note: String? = nil, isTest: Bool) {
        self.target = target
        self.category = category
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = trimmed.flatMap { $0.isEmpty ? nil : String($0.prefix(Self.noteMaxLength)) }
        self.isTest = isTest
    }
}

/// `CreateReportResponse`.
public struct CreatedBarrierReport: Codable, Hashable, Sendable {
    public var report: BarrierReport
    /// An open report of the same category on the same spot existed; it was corroborated instead.
    public var duplicate: Bool

    public init(report: BarrierReport, duplicate: Bool) {
        self.report = report
        self.duplicate = duplicate
    }
}

// MARK: - Service

/// Indoor graph, routes and reports of a place.
///
/// Errors (`DomainError`): `.notFound` from `graph` when the place has no published graph (or is unknown) and from
/// `planRoute` for an unknown checkpoint; `.server(code: "forbidden")` from `reviewReport` for non-contributors;
/// `.server(code: "validation_failed")` for an invalid profile or report; `.server(code: "conflict")` for a review that
/// no longer applies.
public protocol IndoorService: Sendable {
    /// Fresh `GET /v1/me`: the role decides whether report review actions are offered.
    func currentUser() async throws -> CurrentUser
    func graph(placeID: UUID) async throws -> IndoorGraph
    func planRoute(placeID: UUID, from: UUID, to: UUID, profile: NeedsProfileBody) async throws -> RouteResult
    func reports(placeID: UUID, includeClosed: Bool) async throws -> BarrierReportList
    func createReport(placeID: UUID, _ report: NewBarrierReport) async throws -> CreatedBarrierReport
    func reviewReport(id: UUID, action: BarrierReportReviewAction) async throws -> BarrierReport
}

// MARK: - Fixture (previews, tests, UI tests only — always labelled, never shown as real)

/// Labelled indoor fixture for the FX-01 demo building (`FixtureData.fixturePlaceID`): a two-level schematic graph with a
/// lift and a stair link, one isolated checkpoint and two **test** reports. Names start with "FX" so they can never be
/// mistaken for a real venue.
public enum FixtureIndoor {
    public static let placeID = FixtureData.fixturePlaceID

    static func id(_ suffix: String) -> UUID { UUID(uuidString: "00000000-0000-7000-8000-0000000a\(suffix)")! }

    public static let entranceID = UUID(uuidString: "00000000-0000-7000-8000-0000000000c1")!
    public static let lobbyID = id("0c02")
    public static let liftGroundID = id("0c03")
    public static let liftLowerID = id("0c04")
    public static let lowerCorridorID = id("0c05")
    public static let roomID = id("0c06")
    public static let restroomID = id("0c07")
    public static let terraceID = id("0c08")

    public static let doorEdgeID = id("0e01")
    public static let liftWalkEdgeID = id("0e02")
    public static let liftEdgeID = id("0e03")
    public static let lowerWalkEdgeID = id("0e04")
    public static let stairsEdgeID = id("0e05")
    public static let roomDoorEdgeID = id("0e06")
    public static let restroomEdgeID = id("0e07")

    static let groundFloor = id("0f00")
    static let lowerFloor = id("0f01")
    static let upperFloor = id("0f02")

    /// 2026-11-27T10:00:00Z.
    public static let publishedAt = Date(timeIntervalSince1970: 1_795_773_600)

    public static let nodes: [IndoorNode] = [
        IndoorNode(id: entranceID, type: .entrance, name: "FX Main entrance", floorID: groundFloor, floorLevel: 0, floorLabel: "Ground floor", isPrimaryEntrance: true),
        IndoorNode(id: lobbyID, type: .lobby, name: "FX Lobby", floorID: groundFloor, floorLevel: 0, floorLabel: "Ground floor"),
        IndoorNode(id: liftGroundID, type: .elevator, name: "FX Lift (ground)", floorID: groundFloor, floorLevel: 0, floorLabel: "Ground floor"),
        IndoorNode(id: liftLowerID, type: .elevator, name: "FX Lift (-1)", floorID: lowerFloor, floorLevel: -1, floorLabel: "Level -1"),
        IndoorNode(id: lowerCorridorID, type: .corridor, name: "FX Lower corridor", floorID: lowerFloor, floorLevel: -1, floorLabel: "Level -1"),
        IndoorNode(id: roomID, type: .room, name: "FX Room B12", floorID: lowerFloor, floorLevel: -1, floorLabel: "Level -1"),
        IndoorNode(id: restroomID, type: .restroom, name: "FX Accessible restroom", floorID: lowerFloor, floorLevel: -1, floorLabel: "Level -1"),
        IndoorNode(id: terraceID, type: .seatingArea, name: "FX Roof terrace", floorID: upperFloor, floorLevel: 1, floorLabel: "Level 1"),
    ]

    public static let edges: [IndoorEdge] = [
        IndoorEdge(id: doorEdgeID, fromCheckpointID: entranceID, toCheckpointID: lobbyID, mode: .door),
        IndoorEdge(id: liftWalkEdgeID, fromCheckpointID: lobbyID, toCheckpointID: liftGroundID, mode: .walkway),
        IndoorEdge(id: liftEdgeID, fromCheckpointID: liftGroundID, toCheckpointID: liftLowerID, mode: .elevator),
        IndoorEdge(id: lowerWalkEdgeID, fromCheckpointID: liftLowerID, toCheckpointID: lowerCorridorID, mode: .walkway),
        IndoorEdge(id: stairsEdgeID, fromCheckpointID: lobbyID, toCheckpointID: lowerCorridorID, mode: .stairs),
        IndoorEdge(id: roomDoorEdgeID, fromCheckpointID: lowerCorridorID, toCheckpointID: roomID, mode: .door),
        IndoorEdge(id: restroomEdgeID, fromCheckpointID: lowerCorridorID, toCheckpointID: restroomID, mode: .walkway),
    ]

    public static let graph = IndoorGraph(
        placeID: placeID, graphVersionID: id("0a01"), version: 3, publishedAt: publishedAt,
        note: "Demo fixture graph — not a real venue", nodes: nodes, edges: edges,
        coverage: IndoorGraphCoverage(checkpoints: nodes.count, connections: edges.count, isolatedCheckpoints: 1, unknownModeConnections: 0,
                                connectionsWithEvidence: 3, floors: 3),
        isFixture: true
    )

    /// Two labelled **test** reports: an unconfirmed obstruction in the lower corridor and a stale closed-door report.
    public static func reports(now: Date = .now) -> [BarrierReport] {
        [
            BarrierReport(
                id: id("0d11"), placeID: placeID, checkpointID: lowerCorridorID, category: .temporaryObstruction, state: .reported,
                isTest: true, reportedAt: now.addingTimeInterval(-40 * 60), recheckAfter: now.addingTimeInterval(11 * 3600),
                corroborations: 1
            ),
            BarrierReport(
                id: id("0d12"), placeID: placeID, connectionID: roomDoorEdgeID, category: .closedDoor, state: .stale, isTest: true,
                reportedAt: now.addingTimeInterval(-30 * 3600), recheckAfter: now.addingTimeInterval(-6 * 3600)
            ),
        ]
    }

    /// Tour stops of the labelled fixture walkthrough, so "View photo" works without a backend.
    static let tourStops: [UUID: RouteTourStop] = [
        entranceID: RouteTourStop(tourID: FixtureTours.tourID, nodeID: FixtureTours.nodeIDs[0]),
        lobbyID: RouteTourStop(tourID: FixtureTours.tourID, nodeID: FixtureTours.nodeIDs[1]),
        lowerCorridorID: RouteTourStop(tourID: FixtureTours.tourID, nodeID: FixtureTours.nodeIDs[2]),
    ]
}

/// In-memory `IndoorService` for previews, tests and UI tests. Routes over `FixtureIndoor.graph` with a small,
/// deterministic stand-in for the server engine (stairs vs. step-free, a measured and an unmeasured door, the lift, and
/// open reports). Unknown places have no published graph (`.notFound`). `scriptedRoutes` overrides planning in tests.
public actor FakeIndoorService: IndoorService {
    private var graphs: [UUID: IndoorGraph]
    private var reportsByPlace: [UUID: [BarrierReport]]
    private var revisions: [UUID: Int] = [:]
    private var failure: DomainError?
    private var scripted: [RouteResult] = []
    private let user: CurrentUser
    private let clock: @Sendable () -> Date
    public private(set) var planRequests: [(from: UUID, to: UUID)] = []
    public private(set) var reportRequests = 0
    public private(set) var reviews: [(UUID, BarrierReportReviewAction)] = []

    public init(
        graphs: [IndoorGraph] = [FixtureIndoor.graph],
        reports: [BarrierReport]? = nil,
        role: UserRole = .viewer,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.graphs = Dictionary(graphs.map { ($0.placeID, $0) }, uniquingKeysWith: { _, last in last })
        let all = reports ?? FixtureIndoor.reports(now: now())
        self.reportsByPlace = Dictionary(grouping: all, by: \.placeID)
        self.user = CurrentUser(id: UUID(uuidString: "00000000-0000-7000-8000-000000000001")!, kind: "guest", role: role)
        self.clock = now
    }

    /// Every following call fails with `error` (nil clears it).
    public func setFailure(_ error: DomainError?) { failure = error }

    /// The next `planRoute` calls return these results in order (then planning resumes).
    public func script(_ results: [RouteResult]) { scripted = results }

    /// Replaces the reports of a place and bumps its revision (as a server-side change would).
    public func replaceReports(placeID: UUID, _ reports: [BarrierReport]) {
        reportsByPlace[placeID] = reports
        revisions[placeID, default: 0] += 1
    }

    public func currentUser() async throws -> CurrentUser {
        if let failure { throw failure }
        return user
    }

    public func graph(placeID: UUID) async throws -> IndoorGraph {
        if let failure { throw failure }
        guard let graph = graphs[placeID] else { throw DomainError.notFound }
        return graph
    }

    public func reports(placeID: UUID, includeClosed: Bool) async throws -> BarrierReportList {
        reportRequests += 1
        if let failure { throw failure }
        let all = reportsByPlace[placeID] ?? []
        return BarrierReportList(items: includeClosed ? all : all.filter(\.state.isOpen), revision: revision(placeID), asOf: clock())
    }

    public func createReport(placeID: UUID, _ report: NewBarrierReport) async throws -> CreatedBarrierReport {
        if let failure { throw failure }
        guard graphs[placeID] != nil else { throw DomainError.notFound }
        var list = reportsByPlace[placeID] ?? []
        if let index = list.firstIndex(where: { $0.state.isOpen && $0.category == report.category && $0.target == report.target }) {
            list[index].corroborations += 1
            list[index].updatedAt = clock()
            reportsByPlace[placeID] = list
            revisions[placeID, default: 0] += 1
            return CreatedBarrierReport(report: list[index], duplicate: true)
        }
        let now = clock()
        var checkpointID: UUID?
        var connectionID: UUID?
        switch report.target {
        case .checkpoint(let id): checkpointID = id
        case .connection(let id): connectionID = id
        }
        let created = BarrierReport(
            id: UUID(), placeID: placeID, checkpointID: checkpointID, connectionID: connectionID, category: report.category,
            state: .reported, isTest: report.isTest, note: report.note, reportedAt: now, recheckAfter: now.addingTimeInterval(12 * 3600),
            reportedByMe: true
        )
        list.insert(created, at: 0)
        reportsByPlace[placeID] = list
        revisions[placeID, default: 0] += 1
        return CreatedBarrierReport(report: created, duplicate: false)
    }

    public func reviewReport(id: UUID, action: BarrierReportReviewAction) async throws -> BarrierReport {
        if let failure { throw failure }
        guard user.role.isContributor else { throw DomainError.server(code: "forbidden", retryable: false, requestId: nil) }
        for (placeID, var list) in reportsByPlace {
            guard let index = list.firstIndex(where: { $0.id == id }) else { continue }
            let now = clock()
            switch action {
            case .confirm:
                list[index].state = .confirmed
                list[index].confirmedAt = now
            case .resolve:
                list[index].state = .resolved
                list[index].resolvedAt = now
            case .reject:
                list[index].state = .rejected
            }
            list[index].updatedAt = now
            reportsByPlace[placeID] = list
            revisions[placeID, default: 0] += 1
            reviews.append((id, action))
            return list[index]
        }
        throw DomainError.notFound
    }

    private func revision(_ placeID: UUID) -> String { String(revisions[placeID] ?? 0) }

    // MARK: Planning (fixture stand-in for the server engine)

    public func planRoute(placeID: UUID, from: UUID, to: UUID, profile: NeedsProfileBody) async throws -> RouteResult {
        planRequests.append((from, to))
        if let failure { throw failure }
        if !scripted.isEmpty { return scripted.removeFirst() }
        guard let graph = graphs[placeID] else { throw DomainError.notFound }
        guard graph.node(from) != nil, graph.node(to) != nil else { throw DomainError.notFound }
        let constraints = Self.constraints(profile)
        let openReports = (reportsByPlace[placeID] ?? []).filter(\.state.isOpen)
        func refs(_ ids: [UUID]) -> [RouteCheckpointRef] {
            var seen = Set<UUID>()
            return ids.filter { seen.insert($0).inserted }.compactMap { id in
                graph.node(id).map {
                    RouteCheckpointRef(id: $0.id, name: $0.name, type: $0.type, floorLevel: $0.floorLevel, floorLabel: $0.floorLabel,
                                       tourStop: graph.isFixture ? FixtureIndoor.tourStops[$0.id] : nil)
                }
            }
        }
        func result(_ status: RouteStatus, route: RoutePlan? = nil, alternative: RoutePlan? = nil, blockers: [RouteAssessment] = [],
                    blockedPath: [UUID]? = nil, mentioned: [UUID]) -> RouteResult {
            RouteResult(
                placeID: placeID, isFixture: graph.isFixture, graphVersionID: graph.graphVersionID, graphVersion: graph.version,
                reportsRevision: revision(placeID), status: status, route: route, alternative: alternative, blockers: blockers,
                blockedPath: blockedPath, constraints: constraints, checkpoints: refs(mentioned), routeEngineVersion: "fixture-route",
                asOf: clock()
            )
        }
        if from == to { return result(.sameCheckpoint, mentioned: [from]) }

        var assessments: [UUID: [RouteAssessment]] = [:]
        for edge in graph.edges { assessments[edge.id] = Self.assess(edge, constraints: constraints, reports: openReports) }
        var nodeAssessments: [UUID: [RouteAssessment]] = [:]
        for node in graph.nodes { nodeAssessments[node.id] = Self.assess(checkpoint: node.id, constraints: constraints, reports: openReports) }
        func excluded(_ list: [RouteAssessment]) -> Bool {
            list.contains { $0.state == .conflict && ($0.severity == .blocking || $0.severity == .critical) }
        }
        func unverified(_ list: [RouteAssessment]) -> Bool {
            list.contains { $0.state == .unverified && ($0.severity == .blocking || $0.severity == .critical) }
        }
        let compatible = graph.edges.filter { !excluded(assessments[$0.id] ?? []) && !excluded(nodeAssessments[$0.toCheckpointID] ?? []) }
        let verifiedEdges = compatible.filter { !unverified(assessments[$0.id] ?? []) }

        func plan(_ path: [(UUID, IndoorEdge?)]) -> RoutePlan {
            var steps: [RouteStep] = []
            var previous: UUID?
            var floorChanges = 0
            for (index, (node, edge)) in path.enumerated() {
                var list = nodeAssessments[node] ?? []
                var via: RouteStep.Via?
                if let edge, let previous {
                    list = (assessments[edge.id] ?? []) + list
                    via = RouteStep.Via(connectionID: edge.id, fromCheckpointID: previous, mode: edge.mode, reversed: edge.fromCheckpointID != previous)
                    if graph.node(previous)?.floorLevel != graph.node(node)?.floorLevel { floorChanges += 1 }
                }
                steps.append(RouteStep(position: index + 1, checkpointID: node, via: via, assessments: list))
                previous = node
            }
            let all = steps.flatMap(\.assessments)
            let unknowns = all.filter { $0.state == .unverified }.count
            let lengths = path.compactMap(\.1).map(\.lengthM)
            return RoutePlan(
                kind: unverified(all) ? .withUnknowns : .verified, steps: steps, floorChanges: floorChanges,
                lengthM: lengths.contains(nil) ? nil : lengths.compactMap { $0 }.reduce(0, +),
                unknownCount: unknowns, mismatchCount: all.filter { $0.state == .conflict }.count
            )
        }

        if let verified = Self.shortestPath(from: from, to: to, edges: verifiedEdges) {
            let route = plan(verified)
            var alternative: RoutePlan?
            if let shorter = Self.shortestPath(from: from, to: to, edges: compatible), shorter.count < verified.count {
                alternative = plan(shorter)
            }
            let mentioned = verified.map(\.0) + (alternative?.steps.map(\.checkpointID) ?? [])
            return result(.verifiedRoute, route: route, alternative: alternative, mentioned: mentioned)
        }
        if let withUnknowns = Self.shortestPath(from: from, to: to, edges: compatible) {
            return result(.routeWithUnknowns, route: plan(withUnknowns), mentioned: withUnknowns.map(\.0))
        }
        guard let shortest = Self.shortestPath(from: from, to: to, edges: graph.edges) else {
            return result(.notConnected, mentioned: [from, to])
        }
        let blockers = shortest.flatMap { node, edge in
            ((edge.flatMap { assessments[$0.id] }) ?? []) + (nodeAssessments[node] ?? [])
        }.filter { $0.state == .conflict }
        let path = shortest.map(\.0)
        return result(.noCompatibleRoute, blockers: blockers, blockedPath: path, mentioned: path)
    }

    /// The profile settings the fixture planner applies (mirrors the engine's `routeConstraints`).
    static func constraints(_ profile: NeedsProfileBody) -> [RouteAppliedConstraint] {
        func importance(_ ids: RequirementID...) -> (RequirementID, Importance)? {
            ids.compactMap { id in profile.settings[id].flatMap { $0 == .off ? nil : (id, $0) } }.max { $0.1.rank < $1.1.rank }
        }
        var out: [RouteAppliedConstraint] = []
        let p = profile.parameters
        if case let (id, imp)? = importance(.r01), let max = p.maxSteps {
            out.append(RouteAppliedConstraint(factor: .steps, requirementID: id, importance: imp, limit: Double(max), unit: .count))
        }
        if case let (id, imp)? = importance(.r03), let slope = p.maxRampSlopePercent {
            out.append(RouteAppliedConstraint(factor: .rampSlope, requirementID: id, importance: imp, limit: slope, unit: .percent))
        }
        if case let (id, imp)? = importance(RequirementID("R09"), RequirementID("R04")), let width = p.aidClearWidthCm {
            out.append(RouteAppliedConstraint(factor: .clearWidth, requirementID: id, importance: imp, limit: width, unit: .cm))
        }
        if case let (id, imp)? = importance(RequirementID("R10")) {
            out.append(RouteAppliedConstraint(factor: .obstruction, requirementID: id, importance: imp))
        }
        if case let (id, imp)? = importance(RequirementID("R12")) {
            out.append(RouteAppliedConstraint(factor: .surface, requirementID: id, importance: imp))
        }
        return out
    }

    private static func severity(_ importance: Importance?) -> RouteAssessmentSeverity {
        switch importance {
        case .critical: .critical
        case .important: .important
        case .preferred: .preferred
        default: .info
        }
    }

    /// Fixture conditions of a connection: a measured 90 cm entrance door, an unmeasured room door, stairs, the lift.
    static func assess(_ edge: IndoorEdge, constraints: [RouteAppliedConstraint], reports: [BarrierReport]) -> [RouteAssessment] {
        var out: [RouteAssessment] = []
        let steps = constraints.first { $0.factor == .steps }
        let width = constraints.first { $0.factor == .clearWidth }
        switch edge.mode {
        case .stairs, .escalator:
            if let steps, (steps.limit ?? 0) == 0 {
                out.append(RouteAssessment(subjectID: edge.id, factor: .steps, state: .conflict, severity: severity(steps.importance),
                                           requirementID: steps.requirementID, reason: edge.mode == .stairs ? .stairsNotStepFree : .escalatorNotStepFree,
                                           limit: 0, unit: .count))
            } else if let steps {
                out.append(RouteAssessment(subjectID: edge.id, factor: .steps, state: .unverified, severity: severity(steps.importance),
                                           requirementID: steps.requirementID, reason: .stepCountUnknown, detail: .noMeasurement,
                                           limit: steps.limit, unit: .count))
            } else {
                out.append(RouteAssessment(subjectID: edge.id, factor: .steps, state: .caveat, severity: .info, reason: .stepCountUnknown))
            }
        case .door where edge.id == FixtureIndoor.doorEdgeID:
            if let width {
                let ok = 90 >= (width.limit ?? 0)
                out.append(RouteAssessment(subjectID: edge.id, factor: .clearWidth, state: ok ? .satisfied : .conflict,
                                           severity: severity(width.importance), requirementID: width.requirementID,
                                           reason: ok ? .widthWithinLimit : .widthBelowMinimum, value: .number(90), limit: width.limit,
                                           unit: .cm, observationIDs: [FixtureIndoor.id("0b01")], measurementIDs: [FixtureIndoor.id("0d01")]))
            }
        case .door:
            if let width {
                out.append(RouteAssessment(subjectID: edge.id, factor: .clearWidth, state: .unverified, severity: severity(width.importance),
                                           requirementID: width.requirementID, reason: .widthUnknown, detail: .noMeasurement,
                                           limit: width.limit, unit: .cm))
            }
        case .elevator, .platformLift:
            out.append(RouteAssessment(subjectID: edge.id, factor: .elevator, state: .satisfied, severity: severity(steps?.importance),
                                       reason: .elevatorInService, observationIDs: [FixtureIndoor.id("0b02")]))
        case .notSure, .unknown:
            out.append(RouteAssessment(subjectID: edge.id, factor: .connection, state: .unverified, severity: .blocking, reason: .connectionModeUnknown))
        default:
            break
        }
        for report in reports where report.connectionID == edge.id {
            out.append(reportAssessment(report, subject: .connection, subjectID: edge.id, mode: edge.mode))
        }
        return out
    }

    static func assess(checkpoint id: UUID, constraints: [RouteAppliedConstraint], reports: [BarrierReport]) -> [RouteAssessment] {
        reports.filter { $0.checkpointID == id }.map { reportAssessment($0, subject: .checkpoint, subjectID: id, mode: nil) }
    }

    private static func reportAssessment(_ report: BarrierReport, subject: RouteAssessmentSubject, subjectID: UUID, mode: ConnectionMode?) -> RouteAssessment {
        let closure: Set<BarrierReportCategory> = [.elevatorOutOfService, .blockedPath, .closedEntrance, .closedDoor]
        switch report.state {
        case .confirmed:
            let reason: RouteReason = report.category == .elevatorOutOfService ? .elevatorOutOfService
                : closure.contains(report.category) ? .reportConfirmedClosure : .reportConfirmedCondition
            return RouteAssessment(subject: subject, subjectID: subjectID, factor: .report, state: .conflict,
                                   severity: closure.contains(report.category) ? .blocking : .info, reason: reason, reportIDs: [report.id])
        case .stale:
            return RouteAssessment(subject: subject, subjectID: subjectID, factor: .report, state: .caveat, severity: .info,
                                   reason: .reportStale, reportIDs: [report.id])
        default:
            return RouteAssessment(subject: subject, subjectID: subjectID, factor: .report, state: .caveat, severity: .info,
                                   reason: report.category == .temporaryObstruction ? .obstructionReported : .reportUnconfirmed,
                                   reportIDs: [report.id])
        }
    }

    /// Fewest-hops path (breadth-first, edges in graph order for determinism); one-way links only from → to.
    static func shortestPath(from: UUID, to: UUID, edges: [IndoorEdge]) -> [(UUID, IndoorEdge?)]? {
        var previous: [UUID: (UUID, IndoorEdge)] = [:]
        var visited: Set<UUID> = [from]
        var queue = [from]
        while !queue.isEmpty {
            let node = queue.removeFirst()
            if node == to { break }
            for edge in edges {
                let next: UUID? = edge.fromCheckpointID == node ? edge.toCheckpointID
                    : (edge.isBidirectional && edge.toCheckpointID == node ? edge.fromCheckpointID : nil)
                guard let next, !visited.contains(next) else { continue }
                visited.insert(next)
                previous[next] = (node, edge)
                queue.append(next)
            }
        }
        guard visited.contains(to) else { return nil }
        var path: [(UUID, IndoorEdge?)] = [(to, previous[to]?.1)]
        var current = to
        while let entry = previous[current] {
            let before = entry.0
            path.insert((before, previous[before]?.1), at: 0)
            current = before
        }
        return path
    }
}
