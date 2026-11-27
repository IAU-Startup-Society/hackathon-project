import Foundation

/// Evidence counts shown in lists (07 §4.3).
public struct EvidenceSummary: Codable, Hashable, Sendable {
    public var publishedObservations: Int
    public var checkpointsWithEvidence: Int
    public var lastObservedAt: Date?

    public init(publishedObservations: Int, checkpointsWithEvidence: Int, lastObservedAt: Date? = nil) {
        self.publishedObservations = publishedObservations
        self.checkpointsWithEvidence = checkpointsWithEvidence
        self.lastObservedAt = lastObservedAt
    }

    public static let none = EvidenceSummary(publishedObservations: 0, checkpointsWithEvidence: 0)
}

/// A place as it appears in the Explore list / map (`GET /v1/places?bbox=` item).
/// Part 2 maps the generated OpenAPI type onto this; field names follow docs 07 §4.3.
public struct PlaceSummary: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var category: PlaceCategory
    public var location: Coordinate
    public var evidence: EvidenceSummary?
    public var hasTour: Bool?
    /// Present only in personalised queries (`POST /v1/places/query`).
    public var suitability: SuitabilitySummary?
    /// Fixture data must always be labelled "Demo fixture" in the UI.
    public var isFixture: Bool

    public init(
        id: UUID, name: String, category: PlaceCategory, location: Coordinate,
        evidence: EvidenceSummary? = nil, hasTour: Bool? = nil,
        suitability: SuitabilitySummary? = nil, isFixture: Bool
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.location = location
        self.evidence = evidence
        self.hasTour = hasTour
        self.suitability = suitability
        self.isFixture = isFixture
    }
}

/// `{ items, truncated }` list envelope.
public struct PlaceList: Codable, Hashable, Sendable {
    public var items: [PlaceSummary]
    public var truncated: Bool

    public init(items: [PlaceSummary], truncated: Bool = false) {
        self.items = items
        self.truncated = truncated
    }
}

/// Floor of a place; level 0 is the main entrance level (06 §4).
public struct Floor: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var levelIndex: Int
    public var label: String

    public init(id: UUID, levelIndex: Int, label: String) {
        self.id = id
        self.levelIndex = levelIndex
        self.label = label
    }
}

/// A checkpoint inside a place, e.g. "Side entrance (east)" (06 §4.3).
public struct Checkpoint: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var type: CheckpointType
    public var name: String
    public var floorId: UUID?
    public var isPrimaryEntrance: Bool
    public var onMainRoute: Bool
    public var location: Coordinate?
    public var isFixture: Bool

    public init(
        id: UUID, type: CheckpointType, name: String, floorId: UUID? = nil,
        isPrimaryEntrance: Bool = false, onMainRoute: Bool = true,
        location: Coordinate? = nil, isFixture: Bool
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.floorId = floorId
        self.isPrimaryEntrance = isPrimaryEntrance
        self.onMainRoute = onMainRoute
        self.location = location
        self.isFixture = isFixture
    }
}

/// Minimal place detail for Phase 01 (`GET /v1/places/{id}`); observations, tours and provenance arrive later.
public struct PlaceDetail: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var category: PlaceCategory
    public var location: Coordinate
    public var floors: [Floor]
    public var checkpoints: [Checkpoint]
    public var lastUpdatedAt: Date?
    public var isFixture: Bool
    // Phase 03 (07 §4.3 as built): general facts, their sources and evidence counts. Optional for older payloads.
    public var facts: [PlaceFact]?
    public var sources: PlaceSources?
    public var factsAsOf: Date?
    public var hasTour: Bool?
    public var evidence: EvidenceSummary?

    public init(
        id: UUID, name: String, category: PlaceCategory, location: Coordinate,
        floors: [Floor] = [], checkpoints: [Checkpoint] = [], lastUpdatedAt: Date? = nil, isFixture: Bool,
        facts: [PlaceFact]? = nil, sources: PlaceSources? = nil, factsAsOf: Date? = nil,
        hasTour: Bool? = nil, evidence: EvidenceSummary? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.location = location
        self.floors = floors
        self.checkpoints = checkpoints
        self.lastUpdatedAt = lastUpdatedAt
        self.isFixture = isFixture
        self.facts = facts
        self.sources = sources
        self.factsAsOf = factsAsOf
        self.hasTour = hasTour
        self.evidence = evidence
    }
}
