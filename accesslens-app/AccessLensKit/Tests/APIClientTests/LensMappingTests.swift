import Domain
import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing
@testable import APIClient

/// Transport answering every request with one scripted response (status, headers, body) and recording the request.
final class LensStubTransport: ClientTransport, @unchecked Sendable {
    struct Reply: Sendable {
        var status: Int
        var contentType = "application/json"
        var headers: [String: String] = [:]
        var body: Data
    }

    private let lock = NSLock()
    private var replies: [String: Reply]
    private(set) var lastBody: Data?
    private(set) var lastContentType: String?
    private(set) var lastOperation: String?

    init(_ replies: [String: Reply]) { self.replies = replies }

    func send(_ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String) async throws -> (HTTPResponse, HTTPBody?) {
        let data: Data? = if let body { try await Data(collecting: body, upTo: 10 * 1024 * 1024) } else { nil }
        let reply = lock.withLock { () -> Reply? in
            lastBody = data
            lastContentType = request.headerFields[.contentType]
            lastOperation = operationID
            return replies[operationID]
        }
        guard let reply else { throw URLError(.badServerResponse) }
        var fields = HTTPFields()
        fields[.contentType] = reply.contentType
        for (k, v) in reply.headers { fields[HTTPField.Name(k)!] = v }
        return (HTTPResponse(status: .init(code: reply.status), headerFields: fields), HTTPBody(reply.body))
    }
}

struct LensMappingTests {
    static func client(_ replies: [String: LensStubTransport.Reply]) -> (Client, LensStubTransport) {
        let transport = LensStubTransport(replies)
        let client = LiveServices.makeClient(
            environment: APIEnvironment(baseURL: URL(string: "http://127.0.0.1:3320")!),
            transport: transport,
            middlewares: [ResponseCaptureMiddleware()]
        )
        return (client, transport)
    }

    static func problem(_ status: Int, _ code: String, retryable: Bool = false, extra: String = "") -> Data {
        Data(#"{"type":"urn:accesslens:problem:\#(code)","title":"x","status":\#(status),"code":"\#(code)","retryable":\#(retryable),"requestId":"r-1"\#(extra)}"#.utf8)
    }

    static let upload = FrameUpload(
        jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]),
        meta: FrameMetadata(clientFrameId: UUID(), capturedAt: Date(timeIntervalSince1970: 1_795_000_000), orientation: "right",
                            imageWidth: 1152, imageHeight: 1536, sensorWidth: 1920, sensorHeight: 1440,
                            cameraIntrinsics: [1430.1, 0, 961.4, 0, 1430.1, 723.9, 0, 0, 1], trackingState: "normal", hasSceneDepth: false)
    )

    // MARK: Analysis

    @Test func decodesTheContractExampleAnalysis() async throws {
        let (client, transport) = Self.client(["analyzeFrame": .init(status: 200, body: try Recorded.data("lens-analysis.contract"))])
        let result = try await LiveLensService(client: client).analyze(scanId: UUID(), frame: Self.upload)
        #expect(result.provider == .fixture)
        #expect(result.isFixture)
        #expect(result.promptVersion == "kf-2026.11-1")
        #expect(result.findings.count == 2)
        let stairs = result.findings[0]
        #expect(stairs.featureType == .stairs)
        #expect(stairs.region == RegionBox(x0: 0.31, y0: 0.42, x1: 0.78, y1: 0.97))
        #expect(stairs.attributes.visibleStepCount == 4)
        #expect(stairs.attributes.handrailRight == .absent)
        #expect(stairs.reviewState == .suggested)
        #expect(stairs.isFixture)
        #expect(stairs.evidenceFrameId == result.frameId)
        let door = result.findings[1]
        #expect(door.region == nil) // regionHint: null → unknown stays unknown
        #expect(door.limitations == [.partiallyOutOfFrame])
        #expect(result.notSeenInFrame.contains(.ramp))
        #expect(result.notices == [.absenceNotDeterminable, .aiSuggestionsNeedConfirmation])

        // Multipart: an `image` file part and a JSON `meta` part.
        let body = String(decoding: try #require(transport.lastBody), as: UTF8.self)
        #expect(transport.lastContentType?.hasPrefix("multipart/form-data") == true)
        #expect(body.contains(#"name="image""#))
        #expect(body.contains(#"filename="keyframe.jpg""#))
        #expect(body.contains(#"name="meta""#))
        #expect(body.contains("application/json"))
        #expect(body.contains(Self.upload.meta.clientFrameId.uuidString.lowercased()))
        #expect(body.contains(#""orientation""#) && body.contains(#""right""#))
    }

    @Test func decodesARecordedFixtureAnalysisFromTheServer() async throws {
        let (client, _) = Self.client(["analyzeFrame": .init(status: 200, body: try Recorded.data("lens-analysis.recorded"))])
        let result = try await LiveLensService(client: client).analyze(scanId: UUID(), frame: Self.upload)
        #expect(result.isFixture)
        #expect(!result.findings.isEmpty)
        #expect(result.findings.allSatisfy { $0.origin == .aiSuggested && $0.publicationState == .private })
    }

    @Test func rateLimitKeepsRetryAfter() async throws {
        let (client, _) = Self.client(["analyzeFrame": .init(status: 429, contentType: "application/problem+json", headers: ["Retry-After": "17"], body: Self.problem(429, "rate_limited", retryable: true))])
        await #expect(throws: DomainError.rateLimited(retryAfterSeconds: 17)) {
            try await LiveLensService(client: client).analyze(scanId: UUID(), frame: Self.upload)
        }
    }

    @Test(arguments: [
        (503, "analysis_budget_exceeded"), (503, "analysis_provider_unavailable"), (504, "analysis_timeout"),
        (502, "analysis_invalid_output"), (409, "analysis_in_progress"),
    ])
    func analysisFailuresKeepTheirCode(status: Int, code: String) async throws {
        let (client, _) = Self.client(["analyzeFrame": .init(status: status, contentType: "application/problem+json", body: Self.problem(status, code, retryable: status != 503 || code != "analysis_budget_exceeded"))])
        do {
            _ = try await LiveLensService(client: client).analyze(scanId: UUID(), frame: Self.upload)
            Issue.record("expected an error")
        } catch let error as DomainError {
            #expect(error.problemCode == code)
        }
    }

    @Test func scanDetailMapsFramesAndObservations() async throws {
        let (client, _) = Self.client(["getScan": .init(status: 200, body: try Recorded.data("lens-scan-detail.recorded"))])
        let scan = try await LiveLensService(client: client).scan(id: UUID())
        #expect(scan.frames.count == 1)
        #expect(scan.frames[0].isFixture)
        #expect(!scan.findings.isEmpty)
        #expect(scan.findings.allSatisfy { $0.evidenceFrameId == scan.frames[0].id && $0.isFixture })
    }

    // MARK: Review, anchors, publish

    @Test func correctionSendsHumanOnlyAttributes() async throws {
        let observation = try Recorded.data("lens-scan-detail.recorded")
        let json = try JSONSerialization.jsonObject(with: observation) as! [String: Any]
        let first = try JSONSerialization.data(withJSONObject: (json["observations"] as! [[String: Any]])[0])
        let (client, transport) = Self.client(["reviewObservation": .init(status: 200, body: first)])
        _ = try await LiveLensService(client: client).review(
            findingId: UUID(), .correct(.entrance, FindingAttributes(visibleStepCount: 3, stepFreeRoute: .yes, via: .ramp))
        )
        let sent = try JSONSerialization.jsonObject(with: try #require(transport.lastBody)) as! [String: Any]
        #expect(sent["action"] as? String == "correct")
        #expect(sent["featureType"] as? String == "entrance")
        let attributes = try #require(sent["attributes"] as? [String: Any])
        #expect(attributes["stepFreeRoute"] as? String == "yes")
        #expect(attributes["via"] as? String == "ramp")
        #expect(attributes["visibleStepCount"] == nil) // not an entrance attribute
    }

    @Test func anchorRecordIsSentAsArSession() async throws {
        let (client, transport) = Self.client(["recordObservationAnchor": .init(status: 201, body: Data(#"{"id":"01a21e3c-0e22-74c8-8b35-d1afd2a8f1e9","observationId":"01a21e3c-0e22-74c8-8b35-d1afd2a8f1e2","placementMethod":"user_tap"}"#.utf8))])
        let session = UUID()
        try await LiveLensService(client: client).recordAnchor(AnchorPlacementRecord(
            observationId: UUID(), frameRef: session.uuidString.lowercased(), transform: Array(repeating: 0, count: 16),
            placementMethod: .userTap, trackingState: "normal"
        ))
        let sent = try JSONSerialization.jsonObject(with: try #require(transport.lastBody)) as! [String: Any]
        #expect(sent["frameKind"] as? String == "ar_session")
        #expect(sent["placementMethod"] as? String == "user_tap")
        #expect((sent["transform"] as? [Any])?.count == 16)
    }

    @Test func publishDecodesSkipCodesIncludingFixtureData() async throws {
        let (client, transport) = Self.client(["publishScan": .init(status: 200, body: try Recorded.data("lens-publish-fixture.recorded"))])
        let result = try await LiveLensService(client: client).publish(PublishRequest(
            scanId: UUID(), observationIds: [UUID()], mediaIds: [], placeId: UUID(), checkpointId: nil,
            attestation: PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)
        ))
        #expect(result.published.isEmpty)
        #expect(result.skipped.map(\.code) == [.fixtureData, .notFound])
        let sent = try JSONSerialization.jsonObject(with: try #require(transport.lastBody)) as! [String: Any]
        let attestation = try #require(sent["attestation"] as? [String: Bool])
        #expect(attestation == ["hadPermissionToCapture": true, "noIdentifiablePeople": true, "notASensitiveSpace": true])
    }

    @Test func guestPublishIsForbidden() async throws {
        let (client, _) = Self.client(["publishScan": .init(status: 403, contentType: "application/problem+json", body: try Recorded.data("lens-publish-guest.recorded"))])
        do {
            _ = try await LiveLensService(client: client).publish(PublishRequest(
                scanId: UUID(), observationIds: [UUID()], mediaIds: [], placeId: nil, checkpointId: nil,
                attestation: PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)
            ))
            Issue.record("expected forbidden")
        } catch let error as DomainError {
            #expect(error.isForbidden)
        }
    }

    @Test func incompleteAttestationIsNotSent() async throws {
        let (client, transport) = Self.client([:])
        await #expect(throws: DomainError.self) {
            try await LiveLensService(client: client).publish(PublishRequest(
                scanId: UUID(), observationIds: [UUID()], mediaIds: [], placeId: nil, checkpointId: nil,
                attestation: PublishAttestation(hadPermissionToCapture: true)
            ))
        }
        #expect(transport.lastOperation == nil)
    }

    // MARK: Places (ADR-021)

    @Test func duplicateCandidatesAreDecodedFromTheProblemBody() async throws {
        let (client, transport) = Self.client(["createPlace": .init(status: 409, contentType: "application/problem+json", body: try Recorded.data("lens-create-place-duplicate.recorded"))])
        do {
            _ = try await LiveCaptureService(client: client).createPlace(NewPlace(
                name: "T Blok side", category: .education, location: Coordinate(lat: 40.98965, lon: 28.7967), accuracyM: 15,
                source: .mapPin, applePlaceID: "I63802A1B5E3C4D2F"
            ))
            Issue.record("expected possible_duplicate")
        } catch let PlaceWriteError.possibleDuplicate(candidates) {
            #expect(candidates.count == 1)
            #expect(candidates[0].name == "İAÜ Florya Kampüsü — T Blok")
            #expect(candidates[0].distanceM == 7.9)
        }
        let sent = try JSONSerialization.jsonObject(with: try #require(transport.lastBody)) as! [String: Any]
        let location = try #require(sent["location"] as? [String: Any])
        #expect(location["source"] as? String == "map_pin")
        #expect(sent["externalRef"] as? [String: String] == ["provider": "apple_maps", "id": "I63802A1B5E3C4D2F"])
        #expect(sent["confirmNotDuplicate"] == nil)
        #expect(sent["addressText"] == nil) // never MapKit data (ADR-011)
    }

    @Test func missingCheckpointEndpointIsReportedAsUnavailable() async throws {
        let (client, _) = Self.client(["createCheckpoint": .init(status: 404, contentType: "application/problem+json", body: Self.problem(404, "not_found"))])
        await #expect(throws: PlaceWriteError.checkpointCreationUnavailable) {
            try await LiveCaptureService(client: client).createCheckpoint(placeId: UUID(), NewCheckpoint(type: .entrance, name: "Side entrance", floorLevelIndex: 0))
        }
    }

    @Test func nearbyUsesLongitudeFirstBoundingBox() async throws {
        let (client, transport) = Self.client(["listPlaces": .init(status: 200, body: try Recorded.data("places-list.recorded"))])
        let box = GeoMath.boundingBox(around: Coordinate(lat: 40.989583, lon: 28.796667), radiusMeters: 150)
        #expect(box.minLon < 28.796667 && box.maxLon > 28.796667 && box.minLat < 40.989583)
        _ = try await LiveCaptureService(client: client).nearbyPlaces(in: box)
        #expect(transport.lastOperation == "listPlaces")
    }
}
