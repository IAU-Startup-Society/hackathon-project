import Domain
import Foundation
import Testing
@testable import APIClient

/// Suitability, personalised query, search, facts and reviews through the generated client → Domain.
/// `*.recorded.json` were recorded from the local API (engine 1.0.0, FX-01 with published observations) on
/// 2026-11-27; `place-reviews.handwritten.json` is hand-written against the `ReviewList` schema in openapi.json.
@Suite("Suitability over the generated client")
struct SuitabilityMappingTests {
    static let fx01 = UUID(uuidString: "e8c85cf1-57ab-856b-bc34-2c197ae0461b")!
    static let mainEntrance = UUID(uuidString: "0af8d124-263e-8cc0-ac90-f8b496d62ac2")!

    /// Manual wheelchair template with an 80 cm width: the body used for the recordings.
    static var profile: NeedsProfileBody {
        var body = ProfileTemplate.template(.manualWheelchair).makeBody()
        body.parameters.aidClearWidthCm = 80
        return body
    }

    private func makeServices(_ handler: @escaping StubTransport.Handler) -> (any SuitabilityService, LivePlacesService, StubTransport) {
        let transport = StubTransport(handler: handler)
        let live = makeLive(transport: transport)
        return (LiveServices.makeSuitabilityService(sharingClientOf: live.places)!, live.places, transport)
    }

    private func answering(_ operationID: String, with fixture: String) throws -> StubTransport.Handler {
        let body = try Recorded.data(fixture)
        return { op, _, _ in
            if op == "createGuestSession" { return (201, json, Recorded.guestSession(access: "a1")) }
            return op == operationID ? (200, json, body) : (500, json, Recorded.problem(code: "internal_error", status: 500))
        }
    }

    @Test("evaluateSuitability: status, chosen entrance, coverage, ordered results with message keys and args")
    func evaluate() async throws {
        let (service, _, transport) = makeServices(try answering("evaluateSuitability", with: "suitability-evaluate.recorded"))
        let evaluation = try await service.evaluate(placeIDs: [Self.fx01], profile: Self.profile, asOf: nil)
        let result = try #require(evaluation.results.first)

        #expect(result.placeID == Self.fx01)
        #expect(result.isFixture)
        #expect(result.status == .cannotConfirm)
        #expect(result.engineVersion == "1.0.0")
        #expect(result.chosenEntrance == .init(checkpointID: Self.mainEntrance, name: "E1 Main entrance (north)"))
        #expect(result.coverage == .init(known: 5, applicable: 11, weighted: 0.4615))
        #expect(result.results.count == 11)

        let lead = try #require(result.lead)
        #expect(lead.requirementID == .r03)
        #expect(lead.importance == .critical)
        #expect(lead.state == .unknown)
        #expect(lead.reason == .noMeasurement)
        #expect(lead.checkpointID == Self.mainEntrance)
        #expect(lead.message.key == "R03.NO_MEASUREMENT")
        #expect(lead.message.args["limit"] == .number(8.33))
        #expect(lead.message.args["checkpoint"] == .string("E1 Main entrance (north)"))
        #expect(lead.facts.first == SuitabilityFact(key: "step_free_via", value: .string("ramp"), tier: 2))
        #expect(lead.evidence.count == 2 && lead.evidence.allSatisfy { $0.tier == 2 && $0.measurementID == nil })

        let door = try #require(result.results.first { $0.requirementID == .r05 })
        #expect(door.state == .satisfied)
        #expect(door.message.args["operation"] == .string("automatic_sliding"))
        #expect(result.otherEntrances.map(\.name) == ["E2 Side entrance (east)"])
        #expect(result.inactiveRequirements.isEmpty)

        // The request carries exactly the 08 §3 body; place ids are lower-case.
        let sent = try #require(transport.sent.first { $0.operationID == "evaluateSuitability" }?.body)
        let request = try #require(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(request["placeIds"] as? [String] == [Self.fx01.uuidString.lowercased()])
        let profile = try #require(request["profile"] as? NSDictionary)
        let expected = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.profile)) as? NSDictionary)
        #expect(profile == expected)
    }

    @Test("Inactive requirements (missing width) and notFound ids; an unset width is not sent as a value")
    func inactive() async throws {
        let (service, _, transport) = makeServices(try answering("evaluateSuitability", with: "suitability-evaluate-inactive.recorded"))
        var profile = Self.profile
        profile.parameters.aidClearWidthCm = nil
        let evaluation = try await service.evaluate(placeIDs: [Self.fx01], profile: profile, asOf: nil)
        #expect(evaluation.notFound == [UUID(uuidString: "00000000-0000-7000-8000-000000000999")!])
        let result = try #require(evaluation.results.first)
        #expect(result.inactiveRequirements.map(\.requirementID) == [.r04, .r08, .r09])
        #expect(result.inactiveRequirements.allSatisfy { $0.parameter == "aidClearWidthCm" })
        #expect(!result.results.contains { $0.requirementID == .r04 })

        let sent = try #require(transport.sent.first { $0.operationID == "evaluateSuitability" }?.body)
        // The generated encoder omits nil; the API treats an absent parameter like null (checked on :3330).
        let request = try #require(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        let parameters = try #require((request["profile"] as? [String: Any])?["parameters"] as? [String: Any])
        #expect(parameters["aidClearWidthCm"] == nil || parameters["aidClearWidthCm"] is NSNull)
        #expect(parameters["maxSteps"] as? Int == 0)
    }

    @Test("queryPlaces: personal summaries with status, coverage and lead")
    func query() async throws {
        let (service, _, transport) = makeServices(try answering("queryPlaces", with: "places-query.recorded"))
        let area = BoundingBox(minLon: 28.5, minLat: 40.8, maxLon: 29.5, maxLat: 41.3)
        let list = try await service.query(area: area, profile: Self.profile, categories: nil)
        #expect(list.items.count == 2)
        let fx = try #require(list.items.first { $0.id == Self.fx01 })
        #expect(fx.isFixture)
        #expect(fx.hasTour == true)
        #expect(fx.evidence?.publishedObservations == 8)
        #expect(fx.suitability?.status == .cannotConfirm)
        #expect(fx.suitability?.coverage == .init(known: 5, applicable: 11))
        #expect(fx.suitability?.lead == SuitabilityLead(requirementID: .r03, state: .unknown, reason: .noMeasurement))
        let campus = try #require(list.items.first { !$0.isFixture })
        #expect(campus.suitability?.status == .noData)

        let sent = try #require(transport.sent.first { $0.operationID == "queryPlaces" }?.body)
        let request = try #require(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        let bbox = try #require((request["area"] as? [String: Any])?["bbox"] as? [String: Double])
        #expect(bbox == ["minLon": 28.5, "minLat": 40.8, "maxLon": 29.5, "maxLat": 41.3])
        #expect((request["profile"] as? [String: Any])?["settings"] is [String: String])
    }

    @Test("searchPlaces sends q and near (lat,lon, '.' decimals) and maps the list")
    func search() async throws {
        let (service, _, transport) = makeServices(try answering("searchPlaces", with: "places-search.recorded"))
        let list = try await service.search("  Hall ", near: Coordinate(lat: 40.989583, lon: 28.796667))
        #expect(list.items.map(\.id) == [Self.fx01])
        let path = try #require(transport.sent.first { $0.operationID == "searchPlaces" }?.path)
        #expect(path.contains("q=Hall"))
        #expect(path.contains("near=40.989583%2C28.796667") || path.contains("near=40.989583,28.796667"))
    }

    @Test("PlaceDetail carries facts, sources, factsAsOf, hasTour and evidence")
    func detailFacts() async throws {
        let (_, places, _) = makeServices(try answering("getPlace", with: "place-detail-facts.recorded"))
        let detail = try await places.place(id: Self.fx01)
        #expect(detail.hasTour == true)
        #expect(detail.evidence?.publishedObservations == 8)
        #expect(detail.sources == PlaceSources(communityObservations: 8, venueDeclaredObservations: 0, fromFixture: false))
        #expect(detail.factsAsOf != nil)
        let facts = try #require(detail.facts)
        #expect(facts.count == 6)
        let door = try #require(facts.first { $0.key == "door.operation" })
        #expect(door.checkpointID == Self.mainEntrance)
        #expect(door.featureType == "door")
        #expect(door.state == .known)
        #expect(door.value == .string("automatic_sliding"))
        #expect(door.tier == 2)
        #expect(door.observationIDs.count == 2)
        #expect(facts.first { $0.key == "elevator.present" }?.value == .bool(true))
    }

    @Test("listPlaceReviews maps items and the summary")
    func reviews() async throws {
        let (service, _, _) = makeServices(try answering("listPlaceReviews", with: "place-reviews.handwritten"))
        let list = try await service.reviews(placeID: Self.fx01)
        #expect(list.summary == ReviewSummary(count: 2, stepFreeYes: 1, stepFreePartly: 1, restroomYes: 1, restSpotsYes: 1))
        #expect(list.items.count == 2)
        #expect(list.items[0].authorHandle == "ramp-checker")
        #expect(list.items[0].answers.stepFreeEntry == "partly")
        #expect(list.items[1].isMine)
        #expect(list.items[1].body == nil)
    }

    @Test("Problem responses map to DomainError")
    func problem() async throws {
        let (service, _, _) = makeServices { op, _, _ in
            op == "createGuestSession" ? (201, json, Recorded.guestSession(access: "a1")) : (429, problemJSON, Recorded.problem(code: "rate_limited", status: 429, retryable: true))
        }
        await #expect(throws: DomainError.rateLimited(retryAfterSeconds: nil)) {
            _ = try await service.query(area: BoundingBox(minLon: 0, minLat: 0, maxLon: 1, maxLat: 1), profile: Self.profile, categories: nil)
        }
    }
}
