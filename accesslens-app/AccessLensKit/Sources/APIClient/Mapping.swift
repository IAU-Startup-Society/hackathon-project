import Domain
import Foundation

/// Generated contract types → Domain models. Generated types never leave APIClient.
enum Mapping {
    static func placeList(_ dto: Components.Schemas.PlaceList) -> PlaceList {
        PlaceList(items: dto.items.map(placeSummary), truncated: dto.truncated)
    }

    static func placeSummary(_ dto: Components.Schemas.PlaceSummary) -> PlaceSummary {
        PlaceSummary(
            id: uuid(dto.id),
            name: dto.name,
            category: .make(rawValue: dto.category.rawValue),
            location: Coordinate(lat: dto.location.lat, lon: dto.location.lon),
            evidence: evidence(dto.evidence),
            hasTour: dto.hasTour,
            suitability: nil, // v0 list carries no personal result
            isFixture: dto.isFixture
        )
    }

    static func placeDetail(_ dto: Components.Schemas.PlaceDetail) -> PlaceDetail {
        PlaceDetail(
            id: uuid(dto.id),
            name: dto.name,
            category: .make(rawValue: dto.category.rawValue),
            location: Coordinate(lat: dto.location.lat, lon: dto.location.lon),
            floors: dto.floors.map { Floor(id: uuid($0.id), levelIndex: $0.levelIndex, label: $0.label) },
            checkpoints: dto.checkpoints.map(checkpoint),
            lastUpdatedAt: dto.lastUpdatedAt,
            isFixture: dto.isFixture,
            // Phase 03 additions (Mapping+Suitability.swift).
            facts: placeFacts(dto.facts),
            sources: placeSources(dto.sources),
            factsAsOf: dto.factsAsOf,
            hasTour: dto.hasTour,
            evidence: evidence(dto.evidence)
        )
    }

    static func checkpoint(_ dto: Components.Schemas.Checkpoint) -> Checkpoint {
        Checkpoint(
            id: uuid(dto.id),
            type: .make(rawValue: dto._type.rawValue),
            name: dto.name,
            floorId: dto.floorId.flatMap(UUID.init(uuidString:)),
            isPrimaryEntrance: dto.isPrimaryEntrance,
            onMainRoute: dto.onMainRoute,
            location: dto.location.map { Coordinate(lat: $0.lat, lon: $0.lon) },
            isFixture: dto.isFixture
        )
    }

    static func evidence(_ dto: Components.Schemas.PlaceEvidenceSummary) -> EvidenceSummary {
        EvidenceSummary(
            publishedObservations: dto.publishedObservations,
            checkpointsWithEvidence: dto.checkpointsWithEvidence,
            lastObservedAt: dto.lastObservedAt
        )
    }

    static func user(_ dto: Components.Schemas.User) throws -> CurrentUser {
        CurrentUser(id: uuid(dto.id), kind: dto.kind.rawValue, role: .make(rawValue: dto.role.rawValue), displayHandle: dto.displayHandle)
    }

    /// The contract declares `format: uuid`; the generator keeps it as `String`.
    static func uuid(_ string: String) -> UUID {
        UUID(uuidString: string) ?? UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    }
}
