import Foundation

// Live 2.0: stateless live-frame semantic analysis (`POST /v1/live/frames`, docs/live-2/04). Live results are
// ephemeral, unverified hints for the camera overlay — never facts about a place and never published.

/// One on-device detection offered to the cloud as evidence.
public struct LiveLocalDetection: Sendable, Hashable {
    public var trackRef: String
    public var localLabel: String
    /// `[x0, y0, x1, y1]` upright-normalised, top-left origin.
    public var box: [Double]
    public var inEstimatedPath: Bool?

    public init(trackRef: String, localLabel: String, box: [Double], inEstimatedPath: Bool?) {
        self.trackRef = trackRef
        self.localLabel = localLabel
        self.box = box
        self.inEstimatedPath = inEstimatedPath
    }
}

public struct LiveFrameUpload: Sendable {
    public var frameId: UUID
    public var capturedAt: Date
    /// Upright JPEG without metadata, long edge ≤ 1024.
    public var jpeg: Data
    public var width: Int
    public var height: Int
    /// `LiveNeed` codes.
    public var needs: [String]
    public var localDetections: [LiveLocalDetection]

    public init(frameId: UUID, capturedAt: Date, jpeg: Data, width: Int, height: Int, needs: [String], localDetections: [LiveLocalDetection]) {
        self.frameId = frameId
        self.capturedAt = capturedAt
        self.jpeg = jpeg
        self.width = width
        self.height = height
        self.needs = needs
        self.localDetections = localDetections
    }
}

/// One coded cloud observation (`LiveObservation`). Strings are the wire codes; the app writes the words.
public struct LiveSemanticObservation: Sendable, Hashable {
    public var trackRef: String?
    public var category: String
    public var kind: String
    public var visibility: String
    public var box: [Double]?
    public var pathRelation: String
    public var impact: String
    public var uncertainty: [String]

    public init(trackRef: String?, category: String, kind: String, visibility: String, box: [Double]?, pathRelation: String, impact: String, uncertainty: [String]) {
        self.trackRef = trackRef
        self.category = category
        self.kind = kind
        self.visibility = visibility
        self.box = box
        self.pathRelation = pathRelation
        self.impact = impact
        self.uncertainty = uncertainty
    }
}

public struct LiveSemanticResult: Sendable {
    public var frameId: UUID
    public var provider: AIProvider
    public var model: String
    public var isFixture: Bool
    public var latencyMs: Int
    public var sceneQuality: String
    public var observations: [LiveSemanticObservation]
    public var notices: [String]

    public init(frameId: UUID, provider: AIProvider, model: String, isFixture: Bool, latencyMs: Int, sceneQuality: String, observations: [LiveSemanticObservation], notices: [String]) {
        self.frameId = frameId
        self.provider = provider
        self.model = model
        self.isFixture = isFixture
        self.latencyMs = latencyMs
        self.sceneQuality = sceneQuality
        self.observations = observations
        self.notices = notices
    }
}

extension LensService {
    /// Default: live cloud analysis is not available from this service (the Lens then runs local-only and says so).
    public func analyzeLive(_ frame: LiveFrameUpload) async throws -> LiveSemanticResult {
        throw DomainError.server(code: "analysis_provider_unavailable", retryable: false, requestId: nil)
    }
}

extension FakeLensService {
    /// Labelled demo result (`isFixture`): the first local detection comes back as a chair in the walkway, plus one
    /// unlocated staircase — mirrors the backend's live fixture so the simulator exercises fusion.
    public func analyzeLive(_ frame: LiveFrameUpload) async throws -> LiveSemanticResult {
        let first = frame.localDetections.first
        return LiveSemanticResult(
            frameId: frame.frameId, provider: .fixture, model: "fixture-live-v0", isFixture: true, latencyMs: 0,
            sceneQuality: "good",
            observations: [
                LiveSemanticObservation(
                    trackRef: first?.trackRef, category: "chair", kind: "temporary_object", visibility: "observed",
                    box: first?.box ?? [0.38, 0.45, 0.62, 0.88], pathRelation: "in_walkway", impact: "may_block_passage",
                    uncertainty: ["scale_not_determinable"]
                ),
                LiveSemanticObservation(
                    trackRef: nil, category: "stairs", kind: "structural", visibility: "partially_observed", box: nil,
                    pathRelation: "unclear", impact: "level_change", uncertainty: ["partially_out_of_frame"]
                ),
            ],
            notices: ["ABSENCE_NOT_DETERMINABLE", "NO_MEASUREMENTS"]
        )
    }
}
