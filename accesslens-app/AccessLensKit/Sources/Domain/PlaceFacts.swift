import Foundation

/// A fact value from the API: string, number, boolean or null.
public enum FactValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case none

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .none }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .none: try c.encodeNil()
        }
    }

    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var number: Double? { if case .number(let n) = self { n } else { nil } }
    public var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
}

/// Resolution state of a general fact.
public enum FactState: OpenEnum {
    case known, conflicting, stale
    case unknown(String)

    private static let all: [(FactState, String)] = [(.known, "known"), (.conflicting, "conflicting"), (.stale, "stale")]

    public static func make(rawValue: String) -> FactState { all.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.all.first { $0.0 == self }!.1
    }
}

/// Unit of a numeric fact.
public enum FactUnit: String, Codable, Hashable, Sendable {
    case cm, percent, count
}

/// A general (not personalised) fact about a place, e.g. `steps.count = 4` at the side entrance (04 §5.4 "What's here").
public struct PlaceFact: Codable, Hashable, Sendable {
    public var checkpointID: UUID?
    /// e.g. `steps.count`, `door.clear_width_cm`, `elevator.status`, `ramp.present`, `step_free_route`.
    public var key: String
    public var featureType: String
    public var state: FactState
    public var value: FactValue
    public var unit: FactUnit?
    public var uncertainty: Double?
    public var tier: Int?
    public var lastObservedAt: Date?
    public var observationIDs: [UUID]
    public var notes: [String]

    public init(
        checkpointID: UUID?, key: String, featureType: String, state: FactState = .known, value: FactValue,
        unit: FactUnit? = nil, uncertainty: Double? = nil, tier: Int? = nil, lastObservedAt: Date? = nil,
        observationIDs: [UUID] = [], notes: [String] = []
    ) {
        self.checkpointID = checkpointID
        self.key = key
        self.featureType = featureType
        self.state = state
        self.value = value
        self.unit = unit
        self.uncertainty = uncertainty
        self.tier = tier
        self.lastObservedAt = lastObservedAt
        self.observationIDs = observationIDs
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case checkpointID = "checkpointId", key, featureType, state, value, unit, uncertainty, tier, lastObservedAt
        case observationIDs = "observationIds", notes
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        checkpointID = try c.decodeIfPresent(UUID.self, forKey: .checkpointID)
        key = try c.decode(String.self, forKey: .key)
        featureType = try c.decode(String.self, forKey: .featureType)
        state = try c.decode(FactState.self, forKey: .state)
        // A null value may arrive as an absent key after the generated-type round trip.
        value = try c.decodeIfPresent(FactValue.self, forKey: .value) ?? .none
        unit = (try? c.decodeIfPresent(FactUnit.self, forKey: .unit)) ?? nil
        uncertainty = try c.decodeIfPresent(Double.self, forKey: .uncertainty)
        tier = try c.decodeIfPresent(Int.self, forKey: .tier)
        lastObservedAt = try c.decodeIfPresent(Date.self, forKey: .lastObservedAt)
        observationIDs = try c.decodeIfPresent([UUID].self, forKey: .observationIDs) ?? []
        notes = try c.decodeIfPresent([String].self, forKey: .notes) ?? []
    }
}

/// Where a place's facts come from (04 §5.4 "Sources").
public struct PlaceSources: Codable, Hashable, Sendable {
    public var communityObservations: Int
    public var venueDeclaredObservations: Int
    /// True when the facts are the labelled FX-01 demo fixture, not database observations.
    public var fromFixture: Bool

    public init(communityObservations: Int, venueDeclaredObservations: Int, fromFixture: Bool) {
        self.communityObservations = communityObservations
        self.venueDeclaredObservations = venueDeclaredObservations
        self.fromFixture = fromFixture
    }
}
