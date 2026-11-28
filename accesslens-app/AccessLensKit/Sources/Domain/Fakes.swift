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

/// The labelled FIXTURE 360° tour: two equirectangular **test patterns** drawn on the device (grid, yaw/pitch lines,
/// "TEST PATTERN" and compass labels), never photos — the project has no real 360° capture. Separate from
/// `FixtureTours.walkthrough` so the photo walkthrough (and its UI tests) keep their three stops; not listed by
/// `FakeToursService` by default, so no place shows a 360° tour that was never captured. Opened in Debug with
/// `-ALOpenFixturePanorama YES`.
///
/// Both nodes record a `northOffsetDeg` (A: 0, B: 90) so heading preservation can be seen: following the link at yaw
/// +90 in A (heading east) opens B at yaw 180, where B's pattern shows "E".
extension FixtureTours {
    public static let panoramaTourID = id("0008f1")

    public static let panoramaNodeIDs = [id("0008a1"), id("0008a2")]

    public static let panoramaTestPattern: TourDetail = {
        let nodeA = TourNode(
            id: panoramaNodeIDs[0], sortIndex: 0,
            caption: LocalizedText(en: "Test pattern A", tr: "Test deseni A"),
            floorLabel: "Ground floor",
            projection: .equirectangular, initialYawDeg: 0, initialPitchDeg: 0, northOffsetDeg: 0,
            image: .samplePanorama(index: 0),
            hotspots: [
                Hotspot(
                    id: id("0008b1"), kind: .info, anchor: .spherical(yawDeg: -25, pitchDeg: -10),
                    label: LocalizedText(en: "Test point", tr: "Test noktası")
                ),
            ],
            links: [
                TourLink(
                    id: id("0008c1"), toNodeID: panoramaNodeIDs[1],
                    label: LocalizedText(en: "To test pattern B", tr: "Test deseni B'ye"),
                    anchor: .spherical(yawDeg: 90, pitchDeg: -5)
                ),
            ],
            summary: TourNodeSummary(stopNumber: 1, stopCount: 2, observationHotspotCount: 0, infoHotspotCount: 1, exitCount: 1)
        )
        let nodeB = TourNode(
            id: panoramaNodeIDs[1], sortIndex: 1,
            caption: LocalizedText(en: "Test pattern B", tr: "Test deseni B"),
            floorLabel: "Ground floor",
            projection: .equirectangular, initialYawDeg: 0, initialPitchDeg: 0, northOffsetDeg: 90,
            image: .samplePanorama(index: 1),
            hotspots: [],
            links: [
                TourLink(
                    id: id("0008c2"), toNodeID: panoramaNodeIDs[0],
                    label: LocalizedText(en: "Back to test pattern A", tr: "Test deseni A'ya dön"),
                    anchor: .spherical(yawDeg: 0, pitchDeg: -5)
                ),
            ],
            summary: TourNodeSummary(stopNumber: 2, stopCount: 2, observationHotspotCount: 0, infoHotspotCount: 0, exitCount: 1)
        )
        return TourDetail(
            id: panoramaTourID, placeID: FixtureData.fixturePlaceID, placeName: FixtureData.fixturePlace.name,
            kind: .panorama360,
            title: LocalizedText(en: "FX-01 360° viewer test pattern", tr: "FX-01 360° görüntüleyici test deseni"),
            status: .published, version: 1, startNodeID: panoramaNodeIDs[0],
            capturePermission: "Demo fixture: drawn test pattern, no capture",
            publishedAt: observedAt, isFixture: true,
            nodes: [nodeA, nodeB]
        )
    }()
}
