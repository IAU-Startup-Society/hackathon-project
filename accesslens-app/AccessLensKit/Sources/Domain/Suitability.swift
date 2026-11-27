import Foundation

// Personal suitability results (08 §7, §9, §14; 07 §4.4). The engine runs on the server; the app only renders.

/// Per-requirement outcome (08 §2).
public enum RequirementState: OpenEnum {
    case satisfied, notSatisfied, unknown, conflicting, notApplicable
    case unknownValue(String)

    private static let known: [(RequirementState, String)] = [
        (.satisfied, "satisfied"), (.notSatisfied, "not_satisfied"), (.unknown, "unknown"),
        (.conflicting, "conflicting"), (.notApplicable, "not_applicable"),
    ]

    public static func make(rawValue: String) -> RequirementState {
        known.first { $0.1 == rawValue }?.0 ?? .unknownValue(rawValue)
    }

    public var rawValue: String {
        if case .unknownValue(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// Reason codes (08 §7.3). Open: a newer engine may add codes; the UI then shows a neutral fallback.
public enum ReasonCode: OpenEnum, CaseIterable {
    // Satisfied
    case stepFreeRoute, stepsWithinLimit, handrailOK, measuredWithinLimit, doorOperationAccepted, elevatorInService
    case facilityConfirmed, routeRecentlyChecked, surfaceConfirmed
    // Not satisfied
    case stepsExceedLimit, handrailMissing, handrailOneSideOnly, rampTooSteep, widthBelowMinimum
    case doorOperationNotAccepted, elevatorOutOfService, elevatorAbsent, facilityConfirmedAbsent
    case obstructionReported, surfaceIssueReported
    // Unknown
    case noEvidence, noMeasurement, measurementBorderline, methodNotAccepted, evidenceStale, partialRouteCoverage
    case noRouteData, dependsOnUnknown, noRecentCheck, parameterMissing
    // Conflicting
    case conflictingEvidence, conflictingMeasurements
    // Not applicable
    case noStepsOnRoute, noRampOnRoute, singleLevel, noDoor, dependsOnAbsentFacility, noIndoorRoute
    case unknown(String)

    public static let allCases: [ReasonCode] = known.map(\.0)

    private static let known: [(ReasonCode, String)] = [
        (.stepFreeRoute, "STEP_FREE_ROUTE"), (.stepsWithinLimit, "STEPS_WITHIN_LIMIT"), (.handrailOK, "HANDRAIL_OK"),
        (.measuredWithinLimit, "MEASURED_WITHIN_LIMIT"), (.doorOperationAccepted, "DOOR_OPERATION_ACCEPTED"),
        (.elevatorInService, "ELEVATOR_IN_SERVICE"), (.facilityConfirmed, "FACILITY_CONFIRMED"),
        (.routeRecentlyChecked, "ROUTE_RECENTLY_CHECKED"), (.surfaceConfirmed, "SURFACE_CONFIRMED"),
        (.stepsExceedLimit, "STEPS_EXCEED_LIMIT"), (.handrailMissing, "HANDRAIL_MISSING"),
        (.handrailOneSideOnly, "HANDRAIL_ONE_SIDE_ONLY"), (.rampTooSteep, "RAMP_TOO_STEEP"),
        (.widthBelowMinimum, "WIDTH_BELOW_MINIMUM"), (.doorOperationNotAccepted, "DOOR_OPERATION_NOT_ACCEPTED"),
        (.elevatorOutOfService, "ELEVATOR_OUT_OF_SERVICE"), (.elevatorAbsent, "ELEVATOR_ABSENT"),
        (.facilityConfirmedAbsent, "FACILITY_CONFIRMED_ABSENT"), (.obstructionReported, "OBSTRUCTION_REPORTED"),
        (.surfaceIssueReported, "SURFACE_ISSUE_REPORTED"),
        (.noEvidence, "NO_EVIDENCE"), (.noMeasurement, "NO_MEASUREMENT"), (.measurementBorderline, "MEASUREMENT_BORDERLINE"),
        (.methodNotAccepted, "METHOD_NOT_ACCEPTED"), (.evidenceStale, "EVIDENCE_STALE"),
        (.partialRouteCoverage, "PARTIAL_ROUTE_COVERAGE"), (.noRouteData, "NO_ROUTE_DATA"),
        (.dependsOnUnknown, "DEPENDS_ON_UNKNOWN"), (.noRecentCheck, "NO_RECENT_CHECK"), (.parameterMissing, "PARAMETER_MISSING"),
        (.conflictingEvidence, "CONFLICTING_EVIDENCE"), (.conflictingMeasurements, "CONFLICTING_MEASUREMENTS"),
        (.noStepsOnRoute, "NO_STEPS_ON_ROUTE"), (.noRampOnRoute, "NO_RAMP_ON_ROUTE"), (.singleLevel, "SINGLE_LEVEL"),
        (.noDoor, "NO_DOOR"), (.dependsOnAbsentFacility, "DEPENDS_ON_ABSENT_FACILITY"), (.noIndoorRoute, "NO_INDOOR_ROUTE"),
    ]

    public static func make(rawValue: String) -> ReasonCode {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// The lead reason carried by list/map items (`SuitabilitySummary.lead`).
public struct SuitabilityLead: Codable, Hashable, Sendable {
    public var requirementID: RequirementID
    public var state: RequirementState
    public var reason: ReasonCode

    public init(requirementID: RequirementID, state: RequirementState, reason: ReasonCode) {
        self.requirementID = requirementID
        self.state = state
        self.reason = reason
    }

    // Coding keys follow the API JSON (07 §4.4) so APIClient can map by JSON.
    enum CodingKeys: String, CodingKey {
        case requirementID = "requirementId", state, reason
    }
}

/// A message argument: the API sends strings or numbers.
public enum MessageArgument: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Double.self) { self = .number(n) } else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        }
    }

    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var number: Double? {
        switch self {
        case .number(let n): n
        case .string(let s): Double(s)
        }
    }
}

/// Localizable message: `key` like `R08.WIDTH_BELOW_MINIMUM`, args like `limit`, `value`, `uncertainty`, `checkpoint`,
/// `steps`, `maxSteps`, `operation`, `condition`, `checkedAt`. The app renders text from its string catalogs (08 §9).
public struct SuitabilityMessage: Codable, Hashable, Sendable {
    public var key: String
    public var args: [String: MessageArgument]

    public init(key: String, args: [String: MessageArgument] = [:]) {
        self.key = key
        self.args = args
    }
}

/// Evidence behind a requirement result.
public struct SuitabilityEvidence: Codable, Hashable, Sendable {
    public var observationID: UUID
    public var measurementID: UUID?
    public var observedAt: Date
    /// Evidence tier 0–4 (08 §6.2).
    public var tier: Int

    public init(observationID: UUID, measurementID: UUID? = nil, observedAt: Date, tier: Int) {
        self.observationID = observationID
        self.measurementID = measurementID
        self.observedAt = observedAt
        self.tier = tier
    }

    enum CodingKeys: String, CodingKey {
        case observationID = "observationId", measurementID = "measurementId", observedAt, tier
    }
}

/// A fact used by a requirement result.
public struct SuitabilityFact: Codable, Hashable, Sendable {
    public var key: String
    public var value: FactValue
    public var tier: Int?

    public init(key: String, value: FactValue, tier: Int?) {
        self.key = key
        self.value = value
        self.tier = tier
    }

    private enum CodingKeys: String, CodingKey { case key, value, tier }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        value = try c.decodeIfPresent(FactValue.self, forKey: .value) ?? .none
        tier = try c.decodeIfPresent(Int.self, forKey: .tier)
    }
}

/// One requirement's result for the active profile.
public struct RequirementResult: Codable, Hashable, Sendable, Identifiable {
    public var requirementID: RequirementID
    /// Only active levels appear (`critical`, `important`, `preferred`).
    public var importance: Importance
    public var state: RequirementState
    public var reason: ReasonCode
    public var checkpointID: UUID?
    public var facts: [SuitabilityFact]
    public var evidence: [SuitabilityEvidence]
    public var notes: [String]
    public var message: SuitabilityMessage

    public var id: RequirementID { requirementID }

    enum CodingKeys: String, CodingKey {
        case requirementID = "requirementId", importance, state, reason, checkpointID = "checkpointId", facts, evidence, notes, message
    }

    public init(
        requirementID: RequirementID, importance: Importance, state: RequirementState, reason: ReasonCode,
        checkpointID: UUID? = nil, facts: [SuitabilityFact] = [], evidence: [SuitabilityEvidence] = [],
        notes: [String] = [], message: SuitabilityMessage? = nil
    ) {
        self.requirementID = requirementID
        self.importance = importance
        self.state = state
        self.reason = reason
        self.checkpointID = checkpointID
        self.facts = facts
        self.evidence = evidence
        self.notes = notes
        self.message = message ?? SuitabilityMessage(key: "\(requirementID.rawValue).\(reason.rawValue)")
    }

    /// Highest evidence tier behind this result, if any.
    public var bestTier: Int? { evidence.map(\.tier).max() }
    /// Newest evidence date, if any.
    public var newestObservedAt: Date? { evidence.map(\.observedAt).max() }
    public var isVenueDeclaredOnly: Bool { notes.contains("VENUE_DECLARED_ONLY") }
}

/// A requirement switched on whose parameter is missing (08 §14 E1).
public struct InactiveRequirement: Codable, Hashable, Sendable {
    public var requirementID: RequirementID
    public var importance: Importance
    /// `ProfileParameterKey.rawValue`, e.g. `aidClearWidthCm`.
    public var parameter: String

    public init(requirementID: RequirementID, importance: Importance, parameter: String) {
        self.requirementID = requirementID
        self.importance = importance
        self.parameter = parameter
    }

    enum CodingKeys: String, CodingKey {
        case requirementID = "requirementId", importance, parameter
    }
}

/// Another entrance and the requirements it fails.
public struct OtherEntrance: Codable, Hashable, Sendable {
    public var checkpointID: UUID
    public var name: String
    public var failing: [RequirementID]

    public init(checkpointID: UUID, name: String, failing: [RequirementID]) {
        self.checkpointID = checkpointID
        self.name = name
        self.failing = failing
    }

    enum CodingKeys: String, CodingKey {
        case checkpointID = "checkpointId", name, failing
    }
}

/// Full personal result for one place (08 §9). Results are sorted by the engine; the first non-satisfied line is the lead.
public struct SuitabilityResult: Codable, Hashable, Sendable {
    public struct ChosenEntrance: Codable, Hashable, Sendable {
        public var checkpointID: UUID
        public var name: String
        public init(checkpointID: UUID, name: String) {
            self.checkpointID = checkpointID
            self.name = name
        }

        enum CodingKeys: String, CodingKey {
            case checkpointID = "checkpointId", name
        }
    }

    public struct Coverage: Codable, Hashable, Sendable {
        public var known: Int
        public var applicable: Int
        public var weighted: Double?
        public init(known: Int, applicable: Int, weighted: Double? = nil) {
            self.known = known
            self.applicable = applicable
            self.weighted = weighted
        }
    }

    public var placeID: UUID
    public var isFixture: Bool
    public var status: SuitabilityStatus
    public var engineVersion: String
    public var catalogVersion: String
    public var asOf: Date
    public var chosenEntrance: ChosenEntrance?
    public var coverage: Coverage
    public var results: [RequirementResult]
    public var otherEntrances: [OtherEntrance]
    public var inactiveRequirements: [InactiveRequirement]

    enum CodingKeys: String, CodingKey {
        case placeID = "placeId", isFixture, status, engineVersion, catalogVersion, asOf, chosenEntrance, coverage, results
        case otherEntrances, inactiveRequirements
    }

    public init(
        placeID: UUID, isFixture: Bool, status: SuitabilityStatus, engineVersion: String = "", catalogVersion: String = "",
        asOf: Date, chosenEntrance: ChosenEntrance? = nil, coverage: Coverage, results: [RequirementResult],
        otherEntrances: [OtherEntrance] = [], inactiveRequirements: [InactiveRequirement] = []
    ) {
        self.placeID = placeID
        self.isFixture = isFixture
        self.status = status
        self.engineVersion = engineVersion
        self.catalogVersion = catalogVersion
        self.asOf = asOf
        self.chosenEntrance = chosenEntrance
        self.coverage = coverage
        self.results = results
        self.otherEntrances = otherEntrances
        self.inactiveRequirements = inactiveRequirements
    }

    /// The one most important reason: the first result that is not satisfied or not applicable (08 §14 E14).
    public var lead: RequirementResult? {
        results.first { $0.state != .satisfied && $0.state != .notApplicable }
    }

    /// Results of one importance level, in engine order.
    public func results(_ importance: Importance) -> [RequirementResult] {
        results.filter { $0.importance == importance }
    }
}

/// `POST /v1/suitability/evaluate` response.
public struct SuitabilityEvaluation: Hashable, Sendable {
    public var results: [SuitabilityResult]
    public var notFound: [UUID]

    public init(results: [SuitabilityResult], notFound: [UUID] = []) {
        self.results = results
        self.notFound = notFound
    }
}
