import Foundation

/// AccessView tours read access (`listPlaceTours`, `getTour`). Live implementation: APIClient.
public protocol ToursService: Sendable {
    /// Published tours of a place, newest first.
    func tours(placeID: UUID) async throws -> [TourSummary]
    func tour(id: UUID) async throws -> TourDetail
}

/// In-memory tours service for previews, UI tests and the fixture build.
/// The built-in tour is a labelled demo fixture (`isFixture == true`) with drawn sample images, never photos.
public actor FakeToursService: ToursService {
    public enum Behavior: Sendable {
        case succeed
        case fail(DomainError)
    }

    private var behavior: Behavior
    private let tours: [TourDetail]
    private let delay: Duration
    public private(set) var requestedTourIDs: [UUID] = []

    public init(behavior: Behavior = .succeed, tours: [TourDetail] = [FixtureTours.walkthrough], delay: Duration = .zero) {
        self.behavior = behavior
        self.tours = tours
        self.delay = delay
    }

    public func setBehavior(_ behavior: Behavior) {
        self.behavior = behavior
    }

    public func tours(placeID: UUID) async throws -> [TourSummary] {
        if delay > .zero { try await Task.sleep(for: delay) }
        if case .fail(let error) = behavior { throw error }
        return tours.filter { $0.placeID == placeID && $0.status == .published }.map(FixtureTours.summary(of:))
    }

    public func tour(id: UUID) async throws -> TourDetail {
        requestedTourIDs.append(id)
        if delay > .zero { try await Task.sleep(for: delay) }
        if case .fail(let error) = behavior { throw error }
        guard let tour = tours.first(where: { $0.id == id }) else { throw DomainError.notFound }
        return tour
    }
}

/// The labelled FIXTURE tour of `FixtureData.fixturePlaceID`: three stops with drawn sample images,
/// links forward and back, observation hotspots on fixture observations and one info hotspot.
/// Nothing in it describes a real place; anchors are arbitrary positions on the sample drawings.
public enum FixtureTours {
    public static let tourID = UUID(uuidString: "00000000-0000-7000-8000-0000000004f1")!

    static let nodeIDs = [
        UUID(uuidString: "00000000-0000-7000-8000-0000000004a1")!,
        UUID(uuidString: "00000000-0000-7000-8000-0000000004a2")!,
        UUID(uuidString: "00000000-0000-7000-8000-0000000004a3")!,
    ]

    static func id(_ suffix: String) -> UUID {
        UUID(uuidString: "00000000-0000-7000-8000-000000\(suffix)")!
    }

    /// 2026-11-27T10:00:00Z.
    static let observedAt = Date(timeIntervalSince1970: 1_795_773_600)

    static func observation(_ suffix: String, _ feature: HotspotObservation.Feature, _ attributes: HotspotObservation.Attributes, level: HotspotObservation.VerificationLevel) -> HotspotObservation {
        HotspotObservation(
            id: id(suffix), feature: feature, attributes: attributes, checkpointID: nil,
            verificationLevel: level, publicationState: "published",
            observedAt: observedAt, publishedAt: observedAt, isFixture: true
        )
    }

    public static let walkthrough: TourDetail = {
        let entrance = TourNode(
            id: nodeIDs[0], sortIndex: 0,
            caption: LocalizedText(en: "Sample entrance", tr: "Örnek giriş"),
            checkpoint: TourCheckpointRef(id: id("0000c1"), type: .entrance, name: "Main entrance"),
            floorLabel: "Ground floor",
            image: .sample(index: 0),
            hotspots: [
                Hotspot(
                    id: id("0005b1"), kind: .observation, anchor: .image(x: 0.5, y: 0.42),
                    observation: observation("0006b1", .door, .init(doorOperation: "manual_swing"), level: .contributorConfirmed)
                ),
                Hotspot(
                    id: id("0005b2"), kind: .observation, anchor: .image(x: 0.3, y: 0.82),
                    observation: observation(
                        "0006b2", .stairs,
                        .init(visibleStepCount: 2, allStepsVisible: true, handrailLeft: "present", handrailRight: "absent"),
                        level: .none
                    )
                ),
            ],
            links: [
                TourLink(id: id("0007c1"), toNodeID: nodeIDs[1], label: LocalizedText(en: "To the lobby", tr: "Lobiye"), anchor: .image(x: 0.62, y: 0.6)),
            ],
            summary: TourNodeSummary(stopNumber: 1, stopCount: 3, observationHotspotCount: 2, infoHotspotCount: 0, exitCount: 1)
        )
        let lobby = TourNode(
            id: nodeIDs[1], sortIndex: 1,
            caption: LocalizedText(en: "Sample lobby", tr: "Örnek lobi"),
            checkpoint: TourCheckpointRef(id: id("0000c2"), type: .lobby, name: "Lobby"),
            floorLabel: "Ground floor",
            image: .sample(index: 1),
            hotspots: [
                Hotspot(
                    id: id("0005b3"), kind: .observation, anchor: .image(x: 0.22, y: 0.7),
                    label: LocalizedText(en: "Bench", tr: "Bank"),
                    observation: observation("0006b3", .seating, .empty, level: .contributorConfirmed)
                ),
                Hotspot(
                    id: id("0005b4"), kind: .info, anchor: .image(x: 0.75, y: 0.35),
                    label: LocalizedText(en: "Information desk", tr: "Danışma masası")
                ),
            ],
            links: [
                TourLink(id: id("0007c2"), toNodeID: nodeIDs[0], label: LocalizedText(en: "Back to the entrance", tr: "Girişe dön"), anchor: .image(x: 0.1, y: 0.55)),
                TourLink(id: id("0007c3"), toNodeID: nodeIDs[2], label: LocalizedText(en: "To the corridor", tr: "Koridora"), anchor: .image(x: 0.88, y: 0.6)),
            ],
            summary: TourNodeSummary(stopNumber: 2, stopCount: 3, observationHotspotCount: 1, infoHotspotCount: 1, exitCount: 2)
        )
        let corridor = TourNode(
            id: nodeIDs[2], sortIndex: 2,
            caption: LocalizedText(en: "Sample corridor", tr: "Örnek koridor"),
            checkpoint: TourCheckpointRef(id: id("0000c3"), type: .corridor, name: "Corridor"),
            floorLabel: "Ground floor",
            image: .sample(index: 2),
            hotspots: [
                Hotspot(
                    id: id("0005b5"), kind: .observation, anchor: .image(x: 0.5, y: 0.88),
                    observation: observation("0006b5", .surface, .init(condition: "firm_even"), level: .communityCorroborated)
                ),
                Hotspot(
                    id: id("0005b6"), kind: .observation, anchor: .image(x: 0.7, y: 0.5),
                    observation: observation("0006b6", .obstruction, .init(obstructionKind: "furniture", blocksPassage: "partially"), level: .none)
                ),
            ],
            links: [
                TourLink(id: id("0007c4"), toNodeID: nodeIDs[1], label: LocalizedText(en: "Back to the lobby", tr: "Lobiye dön"), anchor: .image(x: 0.5, y: 0.3)),
            ],
            summary: TourNodeSummary(stopNumber: 3, stopCount: 3, observationHotspotCount: 2, infoHotspotCount: 0, exitCount: 1)
        )
        return TourDetail(
            id: tourID, placeID: FixtureData.fixturePlaceID, placeName: FixtureData.fixturePlace.name,
            kind: .photoWalkthrough,
            title: LocalizedText(en: "FX-01 sample walkthrough", tr: "FX-01 örnek tur"),
            status: .published, version: 1, startNodeID: nodeIDs[0],
            capturePermission: "Demo fixture: drawn sample images, no capture",
            publishedAt: observedAt, isFixture: true,
            nodes: [entrance, lobby, corridor]
        )
    }()

    public static func summary(of tour: TourDetail) -> TourSummary {
        TourSummary(
            id: tour.id, placeID: tour.placeID, kind: tour.kind, title: tour.title, status: tour.status,
            version: tour.version, stopCount: tour.nodes.count, publishedAt: tour.publishedAt, isFixture: tour.isFixture
        )
    }
}
