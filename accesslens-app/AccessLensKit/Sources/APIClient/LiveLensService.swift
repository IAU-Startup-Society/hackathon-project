import Domain
import Foundation
import OpenAPIRuntime
import OpenAPIURLSession

/// `LensService` over the Phase 02 contract: `getReadiness`, `createScan`, `analyzeFrame`, `getScan`,
/// `createManualObservation`, `reviewObservation`, `recordObservationAnchor`, `publishScan`.
/// Non-success responses are mapped from the raw problem body (`ResponseCapture`), so `Retry-After` survives.
struct LiveLensService: LensService {
    let client: Client

    func aiProvider() async throws -> AIProvider {
        try await ResponseCapture.run { capture in
            switch try await client.getReadiness() {
            case .ok(let ok): return AIProvider.make(rawValue: try ok.body.json.aiProviderId)
            case .serviceUnavailable(let r): return AIProvider.make(rawValue: try r.body.json.aiProviderId)
            default: throw capture.domainError()
            }
        }
    }

    func createScan(_ scan: NewScan) async throws -> ScanHandle {
        try await ResponseCapture.run { capture in
            let body = Components.Schemas.CreateScanRequest(
                placeId: scan.placeId.map(Mapping.id),
                checkpointId: scan.checkpointId.map(Mapping.id),
                deviceTier: Components.Schemas.DeviceTier(rawValue: scan.deviceTier.rawValue) ?? .photoOnly,
                appVersion: String(scan.appVersion.prefix(32)),
                arSessionId: scan.arSessionId.map(Mapping.id)
            )
            switch try await client.createScan(body: .json(body)) {
            case .created(let created):
                let dto = try created.body.json
                return ScanHandle(id: Mapping.uuid(dto.id), retentionUntil: dto.retentionUntil)
            default: throw capture.domainError()
            }
        }
    }

    func analyze(scanId: UUID, frame: FrameUpload) async throws -> AnalysisResult {
        let meta = try Mapping.frameMetaDTO(frame.meta)
        return try await ResponseCapture.run { capture in
            typealias Part = Operations.AnalyzeFrame.Input.Body.MultipartFormPayload
            let parts: [Part] = [
                .image(.init(payload: .init(body: HTTPBody(frame.jpeg)), filename: "keyframe.jpg")),
                .meta(.init(payload: .init(body: meta))),
            ]
            let output = try await client.analyzeFrame(
                path: .init(scanId: Mapping.id(scanId)),
                body: .multipartForm(MultipartBody(parts))
            )
            switch output {
            case .ok(let ok): return Mapping.analysis(try ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func scan(id: UUID) async throws -> ScanDetail {
        try await ResponseCapture.run { capture in
            switch try await client.getScan(path: .init(scanId: Mapping.id(id))) {
            case .ok(let ok): return Mapping.scanDetail(try ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func addManualFinding(scanId: UUID, _ manual: ManualFinding) async throws -> Finding {
        let body = try Mapping.manualDTO(manual)
        return try await ResponseCapture.run { capture in
            switch try await client.createManualObservation(path: .init(scanId: Mapping.id(scanId)), body: .json(body)) {
            case .created(let created): return Mapping.finding(try created.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func review(findingId: UUID, _ request: ReviewRequest) async throws -> Finding {
        let body = try Mapping.reviewDTO(request)
        return try await ResponseCapture.run { capture in
            switch try await client.reviewObservation(path: .init(observationId: Mapping.id(findingId)), body: .json(body)) {
            case .ok(let ok): return Mapping.finding(try ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func recordAnchor(_ record: AnchorPlacementRecord) async throws {
        let body = try Mapping.anchorDTO(record)
        try await ResponseCapture.run { capture in
            switch try await client.recordObservationAnchor(path: .init(observationId: Mapping.id(record.observationId)), body: .json(body)) {
            case .created: return
            default: throw capture.domainError()
            }
        }
    }

    func publish(_ request: PublishRequest) async throws -> PublishResult {
        guard request.attestation.isComplete else {
            throw DomainError.server(code: "validation_failed", retryable: false, requestId: nil)
        }
        let body = Mapping.publishDTO(request)
        return try await ResponseCapture.run { capture in
            do {
                switch try await client.publishScan(path: .init(scanId: Mapping.id(request.scanId)), body: .json(body)) {
                case .ok: break
                default: throw capture.domainError()
                }
            } catch let error as DomainError {
                throw error
            } catch {
                // A skip code newer than this app's generated enum fails the typed decode; the raw body is still fine.
                if capture.status != 200 { throw error }
            }
            guard let data = capture.body else { throw DomainError.decoding("publishScan: empty body") }
            return Mapping.publishResult(try APIJSON.makeDecoder().decode(Mapping.RawPublishResponse.self, from: data))
        }
    }
}

/// `CaptureService` over `getMe`, `redeemInvite`, `listPlaces`, `getPlace`, `createPlace`, `createCheckpoint`.
struct LiveCaptureService: CaptureService {
    /// ~150 m viewport pages are tiny; the contract allows 1–500.
    static let nearbyLimit = 100
    let client: Client

    func currentUser() async throws -> CurrentUser {
        try await ResponseCapture.run { capture in
            switch try await client.getMe() {
            case .ok(let ok): return try Mapping.user(ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func redeemInvite(code: String, displayHandle: String) async throws -> CurrentUser {
        try await ResponseCapture.run { capture in
            let body = Components.Schemas.RedeemInviteRequest(
                code: code.trimmingCharacters(in: .whitespacesAndNewlines),
                displayHandle: displayHandle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            )
            switch try await client.redeemInvite(body: .json(body)) {
            case .ok(let ok): return try Mapping.user(ok.body.json.user)
            default: throw capture.domainError()
            }
        }
    }

    func nearbyPlaces(in area: BoundingBox) async throws -> [PlaceSummary] {
        try await ResponseCapture.run { capture in
            switch try await client.listPlaces(query: .init(bbox: area.queryValue, limit: Self.nearbyLimit)) {
            case .ok(let ok): return Mapping.placeList(try ok.body.json).items
            default: throw capture.domainError()
            }
        }
    }

    func place(id: UUID) async throws -> PlaceDetail {
        try await ResponseCapture.run { capture in
            switch try await client.getPlace(path: .init(placeId: Mapping.id(id))) {
            case .ok(let ok): return Mapping.placeDetail(try ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func createPlace(_ place: NewPlace) async throws -> PlaceDetail {
        let body = try Mapping.createPlaceDTO(place)
        return try await ResponseCapture.run { capture in
            switch try await client.createPlace(body: .json(body)) {
            case .created(let created): return Mapping.placeDetail(try created.body.json)
            default:
                if capture.status == 409, capture.problem?.code == "possible_duplicate" {
                    throw PlaceWriteError.possibleDuplicate(Mapping.duplicateCandidates(capture.problem))
                }
                throw capture.domainError()
            }
        }
    }

    func createCheckpoint(placeId: UUID, _ checkpoint: NewCheckpoint) async throws -> Checkpoint {
        let body = try Mapping.createCheckpointDTO(checkpoint)
        return try await ResponseCapture.run { capture in
            switch try await client.createCheckpoint(path: .init(placeId: Mapping.id(placeId)), body: .json(body)) {
            case .created(let created): return Mapping.checkpoint(try created.body.json)
            default:
                // Route missing on an older server: the place itself was just loaded, so 404/405/501 mean "no endpoint".
                if let status = capture.status, [404, 405, 501].contains(status) {
                    throw PlaceWriteError.checkpointCreationUnavailable
                }
                throw capture.domainError()
            }
        }
    }
}

extension LiveServices {
    /// Live Lens and capture services on the same guest/contributor session as `auth` (a service returned by
    /// `makeServices`). The client adds `ResponseCaptureMiddleware` so `Retry-After` and problem extensions are kept.
    /// Returns nil for any other auth service (e.g. a fake).
    public static func makeLensServices(
        environment: APIEnvironment, sharingSessionOf auth: any AuthService
    ) -> (lens: any LensService, capture: any CaptureService)? {
        guard let live = auth as? LiveAuthService else { return nil }
        let client = makeClient(
            environment: environment,
            transport: URLSessionTransport(),
            middlewares: [BearerAuthMiddleware(session: live.session), ResponseCaptureMiddleware()]
        )
        return (LiveLensService(client: client), LiveCaptureService(client: client))
    }
}
