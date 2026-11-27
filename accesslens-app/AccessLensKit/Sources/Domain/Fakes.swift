import Foundation

/// In-memory places service for previews, tests and the pre-contract app shell.
/// All built-in sample data is fixture data (`isFixture == true`) and must render with the "Demo fixture" label.
public actor FakePlacesService: PlacesService {
    public enum Behavior: Sendable {
        case succeed(PlaceList)
        case fail(DomainError)
    }

    private var behavior: Behavior
    private var details: [UUID: PlaceDetail]
    private let delay: Duration
    public private(set) var requestedAreas: [BoundingBox] = []

    public init(behavior: Behavior = .succeed(FixtureData.placeList), details: [PlaceDetail] = FixtureData.details, delay: Duration = .zero) {
        self.behavior = behavior
        self.details = Dictionary(uniqueKeysWithValues: details.map { ($0.id, $0) })
        self.delay = delay
    }

    public func setBehavior(_ behavior: Behavior) {
        self.behavior = behavior
    }

    public func places(in area: BoundingBox) async throws -> PlaceList {
        requestedAreas.append(area)
        if delay > .zero { try await Task.sleep(for: delay) }
        switch behavior {
        case .succeed(let list): return list
        case .fail(let error): throw error
        }
    }

    public func place(id: UUID) async throws -> PlaceDetail {
        if delay > .zero { try await Task.sleep(for: delay) }
        guard let detail = details[id] else { throw DomainError.notFound }
        return detail
    }
}

public actor FakeAuthService: AuthService {
    private var user: CurrentUser?
    private let guest: CurrentUser

    public init(guest: CurrentUser = CurrentUser(id: UUID(uuidString: "00000000-0000-7000-8000-000000000001")!, kind: "guest", role: .viewer)) {
        self.guest = guest
    }

    public func ensureSession() async throws -> CurrentUser {
        if let user { return user }
        user = guest
        return guest
    }

    public func signOut() async { user = nil }
}

/// Clearly labelled demo fixtures. Never real places; coordinates are deliberately not on a real building.
public enum FixtureData {
    public static let fixturePlaceID = UUID(uuidString: "00000000-0000-7000-8000-0000000000f1")!

    public static let fixturePlace = PlaceSummary(
        id: fixturePlaceID,
        name: "FX-01 Demo fixture building",
        category: .education,
        location: Coordinate(lat: 0.0005, lon: 0.0005),
        evidence: EvidenceSummary(publishedObservations: 3, checkpointsWithEvidence: 2),
        hasTour: false,
        isFixture: true
    )

    public static let placeList = PlaceList(items: [fixturePlace], truncated: false)

    public static let details: [PlaceDetail] = [
        PlaceDetail(
            id: fixturePlaceID,
            name: fixturePlace.name,
            category: .education,
            location: fixturePlace.location,
            floors: [Floor(id: UUID(uuidString: "00000000-0000-7000-8000-0000000000a1")!, levelIndex: 0, label: "Ground floor")],
            checkpoints: [
                Checkpoint(
                    id: UUID(uuidString: "00000000-0000-7000-8000-0000000000c1")!,
                    type: .entrance, name: "Main entrance", isPrimaryEntrance: true, isFixture: true
                ),
            ],
            isFixture: true,
            facts: FixtureSuitability.facts,
            sources: FixtureSuitability.sources,
            factsAsOf: FixtureSuitability.asOf,
            hasTour: false,
            evidence: EvidenceSummary(publishedObservations: 3, checkpointsWithEvidence: 2)
        ),
    ]
}
