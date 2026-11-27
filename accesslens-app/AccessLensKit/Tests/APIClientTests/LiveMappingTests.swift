import Domain
import Foundation
import Testing
@testable import APIClient

/// Live 2.0: `analyzeLiveFrame` through the generated client (stub transport) — request parts and response mapping.
@Suite("Live 2.0 — analyzeLiveFrame mapping")
struct LiveMappingTests {
    static let body = Data(#"""
    {"schemaVersion":"live-2","frameId":"019372a0-0000-7000-8000-000000000001","provider":"gemini","model":"gemini-3.5-flash-lite",
     "promptVersion":"live-2026.11-1","isFixture":false,"latencyMs":1650,"sceneQuality":"good",
     "observations":[
       {"trackRef":"t3","category":"chair","kind":"temporary_object","visibility":"observed","box":[0.38,0.45,0.62,0.88],
        "pathRelation":"in_walkway","impact":"may_block_passage","uncertainty":["scale_not_determinable"],"verificationRequired":true},
       {"trackRef":null,"category":"cable","kind":"temporary_object","visibility":"partially_observed","box":null,
        "pathRelation":"at_walkway_edge","impact":"trip_hazard","uncertainty":[],"verificationRequired":true}],
     "notices":["ABSENCE_NOT_DETERMINABLE","NO_MEASUREMENTS"]}
    """#.utf8)

    static let upload = LiveFrameUpload(
        frameId: UUID(uuidString: "019372A0-0000-7000-8000-000000000001")!, capturedAt: Date(timeIntervalSince1970: 1_795_000_000),
        jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]), width: 576, height: 768, needs: ["step_free_required", "not_a_code"],
        localDetections: [LiveLocalDetection(trackRef: "t3", localLabel: "chair", box: [0.4, 0.5, 0.6, 0.9], inEstimatedPath: true)]
    )

    @Test func mapsTheResponseAndSendsMultipart() async throws {
        let (client, transport) = LensMappingTests.client(["analyzeLiveFrame": .init(status: 200, body: Self.body)])
        let r = try await LiveLensService(client: client).analyzeLive(Self.upload)
        #expect(r.frameId == Self.upload.frameId)
        #expect(r.provider == .gemini && !r.isFixture && r.latencyMs == 1650)
        #expect(r.observations.count == 2)
        #expect(r.observations[0].trackRef == "t3" && r.observations[0].category == "chair" && r.observations[0].pathRelation == "in_walkway")
        #expect(r.observations[1].box == nil && r.observations[1].impact == "trip_hazard")
        #expect(transport.lastContentType?.hasPrefix("multipart/form-data") == true)
        let sent = String(decoding: transport.lastBody ?? Data(), as: UTF8.self)
        #expect(sent.contains("\"step_free_required\"") && !sent.contains("not_a_code")) // unknown need codes are dropped
        #expect(sent.contains("\"trackRef\":\"t3\"") || sent.contains("\"trackRef\" : \"t3\""))
    }

    @Test func rateLimitKeepsRetryAfter() async {
        let (client, _) = LensMappingTests.client([
            "analyzeLiveFrame": .init(status: 429, contentType: "application/problem+json", headers: ["Retry-After": "17"],
                                      body: LensMappingTests.problem(429, "rate_limited", retryable: true)),
        ])
        await #expect(throws: DomainError.rateLimited(retryAfterSeconds: 17)) {
            _ = try await LiveLensService(client: client).analyzeLive(Self.upload)
        }
    }
}
