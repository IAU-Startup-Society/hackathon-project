import Domain
import Foundation
import Testing
@testable import APIClient

/// Tour contract (`tours.ts`) through the generated client → Domain. The JSON fixtures are hand-written (no tour
/// endpoint was recorded yet) and were checked with `TourDetail.safeParse` / `TourList.safeParse` from
/// `@accesslens/contracts` (attributes = `ObservationAttributes`) on 2026-11-27.
@Suite("Tours over the generated client")
struct TourMappingTests {
    static let tourID = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000a001")!

    private func makeTours(_ handler: @escaping StubTransport.Handler) -> (any ToursService, StubTransport) {
        let transport = StubTransport(handler: handler)
        let live = makeLive(transport: transport)
        let tours = LiveServices.makeToursService(environment: testEnvironment, sharingClientOf: live.places)
        return (tours!, transport)
    }

    @Test("TourDetail decodes and maps: nodes by sortIndex, anchors, hotspots, links, relative media URLs")
    func detail() async throws {
        let body = try Recorded.data("tour-detail.handwritten")
        let (tours, transport) = makeTours { op, _, _ in
            op == "createGuestSession" ? (201, json, Recorded.guestSession(access: "a1")) : (200, json, body)
        }
        let tour = try await tours.tour(id: Self.tourID)

        #expect(tour.kind == .photoWalkthrough)
        #expect(tour.isFixture)
        #expect(tour.version == 2)
        #expect(tour.title == LocalizedText(en: "Fixture Hall walkthrough", tr: "Fixture Hall turu"))
        #expect(tour.nodes.map(\.sortIndex) == [0, 1], "nodes are sorted by sortIndex")
        #expect(tour.startNode?.caption.en == "Main entrance")

        let entrance = tour.nodes[0]
        #expect(entrance.projection == .flat)
        #expect(entrance.checkpoint?.type == .entrance)
        #expect(entrance.floorLabel == "Ground floor")
        #expect(entrance.summary == TourNodeSummary(stopNumber: 1, stopCount: 2, observationHotspotCount: 2, infoHotspotCount: 0, exitCount: 1))
        guard case .remote(let url, let width, let height, let expiresAt) = entrance.image else {
            Issue.record("expected a remote image")
            return
        }
        #expect(url.absoluteString == "http://127.0.0.1:3310/v1/media/0193a1b2-0000-7000-8000-00000000d001/content?v=display&exp=1795776000&sig=abc123")
        #expect(width == 2048 && height == 1536)
        #expect(expiresAt != nil)

        #expect(entrance.hotspots.map(\.id.uuidString) == ["0193A1B2-0000-7000-8000-00000000E001", "0193A1B2-0000-7000-8000-00000000E002"], "server order kept")
        let stairs = entrance.hotspots[0]
        #expect(stairs.kind == .observation)
        #expect(stairs.anchor == .image(x: 0.25, y: 0.75))
        #expect(stairs.label == nil)
        let observation = try #require(stairs.observation)
        #expect(observation.feature == .stairs)
        #expect(observation.verificationLevel == .contributorConfirmed)
        #expect(observation.publicationState == "published")
        #expect(observation.attributes == HotspotObservation.Attributes(visibleStepCount: 3, allStepsVisible: true, handrailLeft: "present", handrailRight: "not_visible"))
        #expect(observation.isFixture)
        #expect(entrance.hotspots[1].label == LocalizedText(en: "Front door", tr: "Ön kapı"))
        #expect(entrance.hotspots[1].observation?.attributes.doorOperation == "manual_swing")

        let link = try #require(entrance.links.first)
        #expect(link.label.tr == "Lobiye")
        #expect(link.anchor == .image(x: 0.5, y: 0.55))
        #expect(link.connectionMode == nil)

        let lobby = tour.nodes[1]
        #expect(lobby.projection == .equirectangular)
        #expect(lobby.hotspots[0].kind == .info)
        #expect(lobby.hotspots[0].observation == nil)
        #expect(lobby.hotspots[0].anchor == .spherical(yawDeg: -45.5, pitchDeg: 10))
        let elevator = try #require(lobby.hotspots.last?.observation)
        #expect(elevator.feature == .elevator)
        #expect(elevator.attributes.status == "operational", "ObservationAttributes human-only keys are mapped")
        #expect(elevator.verificationLevel == .communityCorroborated)
        #expect(lobby.hotspots.last?.anchor == .spherical(yawDeg: 90, pitchDeg: 0))
        #expect(lobby.links[0].connectionMode == "door")
        #expect(lobby.links[0].checkpointConnectionID != nil)
        if case .remote(let panoURL, _, _, _) = lobby.image {
            #expect(panoURL.absoluteString == "https://cdn.example.test/pano.jpg?sig=x", "absolute URLs are used as they are")
        } else {
            Issue.record("expected a remote panorama")
        }

        let call = try #require(transport.sent.first { $0.operationID == "getTour" })
        #expect(call.path == "/v1/tours/0193a1b2-0000-7000-8000-00000000a001")
        #expect(call.authorization == "Bearer a1", "tours share the places client's guest session")
        #expect(transport.count("createGuestSession") == 1)
    }

    @Test("Recorded fixture tour (Phase 04 API on :3340, 2026-11-27) decodes and maps completely")
    func recordedDetail() async throws {
        let body = try Recorded.data("tour-detail.recorded")
        let (tours, _) = makeTours { op, _, _ in
            op == "createGuestSession" ? (201, json, Recorded.guestSession(access: "a1")) : (200, json, body)
        }
        let tour = try await tours.tour(id: UUID(uuidString: "01a21e24-2582-78f0-823c-4607c9c70d45")!)
        #expect(tour.isFixture, "the recorded tour is the labelled FX-01 fixture")
        #expect(tour.kind == .photoWalkthrough)
        #expect(tour.nodes.count == 3)
        #expect(tour.nodes.map(\.summary.stopNumber) == [1, 2, 3])
        #expect(tour.nodes.flatMap(\.hotspots).count == 5)
        #expect(tour.nodes.flatMap(\.links).count == 4)
        for node in tour.nodes {
            #expect(node.summary.exitCount == node.links.count)
            #expect(node.summary.observationHotspotCount == node.hotspots.filter { $0.kind == .observation }.count)
            #expect(node.hotspots.compactMap(\.observation).allSatisfy { $0.isFixture && $0.publicationState == "published" })
            for link in node.links { #expect(tour.node(id: link.toNodeID) != nil) }
            guard case .remote(let url, _, _, _) = node.image else {
                Issue.record("expected a remote image")
                continue
            }
            #expect(url.absoluteString.hasPrefix("http://127.0.0.1:3310/v1/media/"))
            #expect(url.query?.contains("sig=") == true)
        }
    }

    @Test("TourList decodes and maps every summary")
    func list() async throws {
        let body = try Recorded.data("tour-list.handwritten")
        let (tours, transport) = makeTours { op, _, _ in
            op == "createGuestSession" ? (201, json, Recorded.guestSession(access: "a1")) : (200, json, body)
        }
        let placeID = UUID(uuidString: "e8c85cf1-57ab-856b-bc34-2c197ae0461b")!
        let items = try await tours.tours(placeID: placeID)
        #expect(items.count == 2)
        #expect(items[0].kind == .photoWalkthrough)
        #expect(items[0].stopCount == 2)
        #expect(items[0].isFixture)
        #expect(items[1].kind == .panorama360)
        #expect(items[1].publishedAt == nil)
        #expect(transport.sent.last?.path == "/v1/places/e8c85cf1-57ab-856b-bc34-2c197ae0461b/tours")
    }

    @Test("Problem details map to domain errors")
    func problems() async throws {
        let (tours, _) = makeTours { op, _, _ in
            op == "createGuestSession"
                ? (201, json, Recorded.guestSession(access: "a1"))
                : (404, problemJSON, Recorded.problem(code: "not_found", status: 404))
        }
        await #expect(throws: DomainError.notFound) { try await tours.tour(id: Self.tourID) }

        let (limited, _) = makeTours { op, _, _ in
            op == "createGuestSession"
                ? (201, json, Recorded.guestSession(access: "a1"))
                : (429, problemJSON, Recorded.problem(code: "rate_limited", status: 429, retryable: true))
        }
        await #expect(throws: DomainError.rateLimited(retryAfterSeconds: nil)) { try await limited.tours(placeID: Self.tourID) }
    }

    @Test("A fake places service yields no live tours service")
    func noLiveToursForFakes() {
        #expect(LiveServices.makeToursService(environment: testEnvironment, sharingClientOf: FakePlacesService()) == nil)
    }

    @Test(
        "Media URLs resolve against the API base URL without doubling its path",
        arguments: [
            ("http://127.0.0.1:3310", "/v1/media/m/content?v=display&sig=a%2Bb", "http://127.0.0.1:3310/v1/media/m/content?v=display&sig=a%2Bb"),
            ("https://api.example.test/", "/v1/media/m/content?sig=s", "https://api.example.test/v1/media/m/content?sig=s"),
            ("https://api.example.test/v1", "/v1/media/m/content?sig=s", "https://api.example.test/v1/media/m/content?sig=s"),
            ("https://api.example.test/api/", "/v1/media/m/content?sig=s", "https://api.example.test/api/v1/media/m/content?sig=s"),
            ("http://127.0.0.1:3310", "https://cdn.example.test/x.jpg", "https://cdn.example.test/x.jpg"),
        ]
    )
    func mediaURL(base: String, raw: String, expected: String) throws {
        let url = Mapping.mediaURL(raw, baseURL: try #require(URL(string: base)))
        #expect(url?.absoluteString == expected)
    }

    @Test("A media path that is neither absolute nor path-absolute is rejected")
    func mediaURLRejectsRelative() {
        #expect(Mapping.mediaURL("media/x", baseURL: URL(string: "http://127.0.0.1:3310")!) == nil)
    }
}
