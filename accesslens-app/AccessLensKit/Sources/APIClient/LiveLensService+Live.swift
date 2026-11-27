import Domain
import Foundation
import OpenAPIRuntime

// Live 2.0: `analyzeLiveFrame` (`POST /v1/live/frames`, stateless). Errors are mapped like the keyframe route:
// `DomainError.rateLimited(retryAfterSeconds:)`, `.server(code: "analysis_*")`, `.offline`…

extension LiveLensService {
    func analyzeLive(_ frame: LiveFrameUpload) async throws -> LiveSemanticResult {
        let meta = Components.Schemas.LiveFrameMeta(
            frameId: Mapping.id(frame.frameId),
            capturedAt: frame.capturedAt,
            imageWidth: frame.width,
            imageHeight: frame.height,
            needs: frame.needs.compactMap(Components.Schemas.LiveNeed.init(rawValue:)),
            localDetections: frame.localDetections.prefix(20).map {
                Components.Schemas.LiveLocalDetection(
                    trackRef: $0.trackRef, localLabel: String($0.localLabel.prefix(32)), box: $0.box, inEstimatedPath: $0.inEstimatedPath
                )
            }
        )
        return try await ResponseCapture.run { capture in
            typealias Part = Operations.AnalyzeLiveFrame.Input.Body.MultipartFormPayload
            let parts: [Part] = [
                .image(.init(payload: .init(body: HTTPBody(frame.jpeg)), filename: "live.jpg")),
                .meta(.init(payload: .init(body: meta))),
            ]
            switch try await client.analyzeLiveFrame(body: .multipartForm(MultipartBody(parts))) {
            case .ok(let ok): return Mapping.liveResult(try ok.body.json)
            default: throw capture.domainError()
            }
        }
    }
}

extension Mapping {
    static func liveResult(_ dto: Components.Schemas.LiveAnalysisResponse) -> LiveSemanticResult {
        LiveSemanticResult(
            frameId: uuid(dto.frameId),
            provider: AIProvider.make(rawValue: dto.provider.rawValue),
            model: dto.model,
            isFixture: dto.isFixture,
            latencyMs: dto.latencyMs,
            sceneQuality: dto.sceneQuality.rawValue,
            observations: dto.observations.map {
                LiveSemanticObservation(
                    trackRef: $0.trackRef, category: $0.category.rawValue, kind: $0.kind.rawValue,
                    visibility: $0.visibility.rawValue, box: $0.box, pathRelation: $0.pathRelation.rawValue,
                    impact: $0.impact.rawValue, uncertainty: $0.uncertainty.map(\.rawValue)
                )
            },
            notices: dto.notices.map(\.rawValue)
        )
    }
}
