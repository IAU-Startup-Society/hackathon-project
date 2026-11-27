import Domain
import Foundation
import OpenAPIURLSession

/// `CheckpointChainService` over `getPlaceChain` (P05-T06).
struct LiveCheckpointChainService: CheckpointChainService {
    let client: Client

    func chain(placeID: UUID) async throws -> CheckpointChain {
        try await ResponseCapture.run { capture in
            switch try await client.getPlaceChain(path: .init(placeId: Mapping.id(placeID))) {
            case .ok(let ok): return Mapping.chain(try ok.body.json)
            default: throw capture.domainError()
            }
        }
    }
}

extension Mapping {
    static func chain(_ dto: Components.Schemas.CheckpointChain) -> CheckpointChain {
        CheckpointChain(
            placeID: uuid(dto.placeId),
            startCheckpointID: dto.startCheckpointId.flatMap(UUID.init(uuidString:)),
            steps: dto.steps.map { step in
                ChainStep(
                    position: step.position,
                    item: ChainCheckpoint(checkpoint: checkpoint(step.checkpoint), floorLabel: step.floorLabel, facts: placeFacts(step.facts) ?? []),
                    via: step.via.map {
                        ChainStep.Via(connectionID: uuid($0.connectionId), fromCheckpointID: uuid($0.fromCheckpointId), mode: .make(rawValue: $0.mode.rawValue))
                    }
                )
            },
            unreached: dto.unreached.map {
                ChainCheckpoint(checkpoint: checkpoint($0.checkpoint), floorLabel: $0.floorLabel, facts: placeFacts($0.facts) ?? [])
            },
            isFixture: dto.isFixture,
            factsAsOf: dto.factsAsOf
        )
    }
}

extension LiveServices {
    /// Live chain service on the same guest/contributor session as `auth` (a service returned by `makeServices`).
    /// Returns nil for any other auth service (e.g. a fake).
    public static func makeCheckpointChainService(
        environment: APIEnvironment, sharingSessionOf auth: any AuthService
    ) -> (any CheckpointChainService)? {
        guard let live = auth as? LiveAuthService else { return nil }
        let client = makeClient(
            environment: environment,
            transport: URLSessionTransport(),
            middlewares: [BearerAuthMiddleware(session: live.session), ResponseCaptureMiddleware()]
        )
        return LiveCheckpointChainService(client: client)
    }
}
