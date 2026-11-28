import Domain
import Foundation
import OpenAPIURLSession

/// `IndoorService` over `getMe`, `getPlaceGraph`, `planRoute`, `listPlaceReports`, `createPlaceReport`, `reviewReport`.
///
/// Every call goes through `ResponseCapture`: non-success responses map from the raw problem body, and success bodies
/// are decoded from the raw bytes into open Domain enums (see `Mapping+Indoor.swift`), so a typed-decode failure of the
/// generated client on a newer enum value is ignored when the status was a success.
struct LiveIndoorService: IndoorService {
    let client: Client

    func currentUser() async throws -> CurrentUser {
        try await ResponseCapture.run { capture in
            switch try await client.getMe() {
            case .ok(let ok): return try Mapping.user(ok.body.json)
            default: throw capture.domainError()
            }
        }
    }

    func graph(placeID: UUID) async throws -> IndoorGraph {
        try await Self.raw(success: 200) { capture in
            switch try await client.getPlaceGraph(path: .init(placeId: Mapping.id(placeID))) {
            case .ok: return
            default: throw capture.domainError()
            }
        }.map(Mapping.indoorGraph)
    }

    func planRoute(placeID: UUID, from: UUID, to: UUID, profile: NeedsProfileBody) async throws -> RouteResult {
        let body = try Mapping.planRouteDTO(from: from, to: to, profile: profile)
        return try await Self.raw(success: 200) { capture in
            switch try await client.planRoute(path: .init(placeId: Mapping.id(placeID)), body: .json(body)) {
            case .ok: return
            default: throw capture.domainError()
            }
        }.map(Mapping.routeResult)
    }

    func reports(placeID: UUID, includeClosed: Bool) async throws -> BarrierReportList {
        try await Self.raw(success: 200) { capture in
            switch try await client.listPlaceReports(
                path: .init(placeId: Mapping.id(placeID)), query: .init(includeClosed: includeClosed ? ._true : nil)
            ) {
            case .ok: return
            default: throw capture.domainError()
            }
        }.map(Mapping.reportList)
    }

    func createReport(placeID: UUID, _ report: NewBarrierReport) async throws -> CreatedBarrierReport {
        let body = try Mapping.createReportDTO(report)
        return try await Self.raw(success: 201) { capture in
            switch try await client.createPlaceReport(path: .init(placeId: Mapping.id(placeID)), body: .json(body)) {
            case .created: return
            default: throw capture.domainError()
            }
        }.map(Mapping.createdReport)
    }

    func reviewReport(id: UUID, action: BarrierReportReviewAction) async throws -> BarrierReport {
        try await Self.raw(success: 200) { capture in
            switch try await client.reviewReport(path: .init(reportId: Mapping.id(id)), body: .json(Mapping.reviewReportDTO(action))) {
            case .ok: return
            default: throw capture.domainError()
            }
        }.map(Mapping.barrierReport)
    }

    /// Runs `call` in a capture box and returns the raw success body. A generated-type decode failure is tolerated
    /// when the server answered with `success` (the raw body is decoded leniently afterwards).
    private static func raw(success: Int, _ call: (CapturedResponse) async throws -> Void) async throws -> RawBody {
        try await ResponseCapture.run { capture in
            do {
                try await call(capture)
            } catch let error as DomainError {
                throw error
            } catch {
                // No response at all: transport error. Another status: map its problem body.
                guard let status = capture.status else { throw error }
                if status != success { throw capture.domainError() }
            }
            return RawBody(data: capture.body)
        }
    }

    struct RawBody {
        let data: Data?
        func map<T>(_ transform: (Data?) throws -> T) throws -> T { try transform(data) }
    }
}

extension LiveServices {
    /// Live indoor service on the same guest/contributor session as `auth` (a service returned by `makeServices`).
    /// Returns nil for any other auth service (e.g. a fake).
    public static func makeIndoorService(environment: APIEnvironment, sharingSessionOf auth: any AuthService) -> (any IndoorService)? {
        guard let live = auth as? LiveAuthService else { return nil }
        let client = makeClient(
            environment: environment,
            transport: URLSessionTransport(),
            middlewares: [BearerAuthMiddleware(session: live.session), ResponseCaptureMiddleware()]
        )
        return LiveIndoorService(client: client)
    }
}
