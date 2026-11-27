import Domain
import Foundation
import OpenAPIURLSession

/// `ObservationFactsService` over `getMe`, `createMeasurement`, `createVerification` (07 §4.7). Non-success
/// responses are mapped from the raw problem body (`ResponseCapture`).
struct LiveObservationFactsService: ObservationFactsService {
    let client: Client

    func currentUser() async throws -> CurrentUser {
        try await ResponseCapture.run { capture in
            switch try await client.getMe() {
            case .ok(let ok): return try Mapping.user(ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func addMeasurement(observationID: UUID, _ measurement: NewMeasurement) async throws -> RecordedMeasurement {
        let body = try Mapping.createMeasurementDTO(measurement)
        return try await ResponseCapture.run { capture in
            switch try await client.createMeasurement(path: .init(observationId: Mapping.id(observationID)), body: .json(body)) {
            case .created(let created): return Mapping.measurement(try created.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func verify(observationID: UUID, _ verification: NewVerification) async throws -> VerificationReceipt {
        let body = try Mapping.createVerificationDTO(verification)
        return try await ResponseCapture.run { capture in
            switch try await client.createVerification(path: .init(observationId: Mapping.id(observationID)), body: .json(body)) {
            case .created(let created): return Mapping.verification(try created.body.json)
            default: throw capture.domainError()
            }
        }
    }
}

/// `ConnectionsService` over `listConnections`, `createConnection` (07 §4.5).
struct LiveConnectionsService: ConnectionsService {
    let client: Client

    func connections(placeID: UUID) async throws -> [CheckpointConnection] {
        try await ResponseCapture.run { capture in
            switch try await client.listConnections(path: .init(placeId: Mapping.id(placeID))) {
            case .ok(let ok): return try ok.body.json.items.map(Mapping.connection)
            default: throw capture.domainError()
            }
        }
    }

    func createConnection(placeID: UUID, _ connection: NewConnection) async throws -> CheckpointConnection {
        let body = try Mapping.createConnectionDTO(connection)
        return try await ResponseCapture.run { capture in
            switch try await client.createConnection(path: .init(placeId: Mapping.id(placeID)), body: .json(body)) {
            case .created(let created): return Mapping.connection(try created.body.json)
            default: throw capture.domainError()
            }
        }
    }
}

extension LiveServices {
    /// Live measurement/verification and connection services on the same guest/contributor session as `auth`
    /// (a service returned by `makeServices`). Returns nil for any other auth service (e.g. a fake).
    public static func makeObservationFactsServices(
        environment: APIEnvironment, sharingSessionOf auth: any AuthService
    ) -> (facts: any ObservationFactsService, connections: any ConnectionsService)? {
        guard let live = auth as? LiveAuthService else { return nil }
        let client = makeClient(
            environment: environment,
            transport: URLSessionTransport(),
            middlewares: [BearerAuthMiddleware(session: live.session), ResponseCaptureMiddleware()]
        )
        return (LiveObservationFactsService(client: client), LiveConnectionsService(client: client))
    }
}
