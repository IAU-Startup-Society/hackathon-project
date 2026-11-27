import Domain
import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing
@testable import APIClient

// MARK: - Test transport

/// Scripted transport: answers each request from a handler and records what was sent.
final class StubTransport: ClientTransport, @unchecked Sendable {
    struct Sent: Sendable {
        let operationID: String
        let path: String
        let authorization: String?
        let body: Data?
    }

    typealias Handler = @Sendable (_ operationID: String, _ request: HTTPRequest, _ body: Data?) async throws -> (Int, String, Data)

    private let lock = NSLock()
    private var _sent: [Sent] = []
    private let handler: Handler

    init(handler: @escaping Handler) { self.handler = handler }

    var sent: [Sent] { lock.withLock { _sent } }
    func count(_ operationID: String) -> Int { sent.filter { $0.operationID == operationID }.count }

    func send(_ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String) async throws -> (HTTPResponse, HTTPBody?) {
        let data: Data? = if let body { try await Data(collecting: body, upTo: 10 * 1024 * 1024) } else { nil }
        lock.withLock {
            _sent.append(Sent(operationID: operationID, path: request.path ?? "", authorization: request.headerFields[.authorization], body: data))
        }
        let (status, contentType, payload) = try await handler(operationID, request, data)
        var fields = HTTPFields()
        fields[.contentType] = contentType
        return (HTTPResponse(status: .init(code: status), headerFields: fields), HTTPBody(payload))
    }
}

enum Recorded {
    static func data(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    static func guestSession(access: String, refresh: String = "refresh-1", expiresIn: TimeInterval = 900) -> Data {
        let fmt = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let json: [String: Any] = [
            "accessToken": access, "accessTokenExpiresAt": Date.now.addingTimeInterval(expiresIn).formatted(fmt),
            "refreshToken": refresh, "refreshTokenExpiresAt": Date.now.addingTimeInterval(86400 * 30).formatted(fmt),
            "user": ["id": "01a21dd5-afaa-75e8-a3db-ffba89e489c6", "kind": "guest", "role": "viewer", "displayHandle": NSNull()],
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    static func tokenPair(access: String, refresh: String) -> Data {
        let fmt = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let json: [String: Any] = [
            "accessToken": access, "accessTokenExpiresAt": Date.now.addingTimeInterval(900).formatted(fmt),
            "refreshToken": refresh, "refreshTokenExpiresAt": Date.now.addingTimeInterval(86400 * 30).formatted(fmt),
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    static func problem(code: String, status: Int, retryable: Bool = false) -> Data {
        let json: [String: Any] = [
            "type": "urn:accesslens:problem:\(code)", "title": code, "status": status,
            "code": code, "retryable": retryable, "requestId": "req-1",
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }
}

let json = "application/json"
let problemJSON = "application/problem+json"
let testEnvironment = APIEnvironment(baseURL: URL(string: "http://127.0.0.1:3310")!)

/// Wires the same graph as `LiveServices.makeServices`, but over a stub transport.
func makeLive(transport: StubTransport, store: any TokenStore = InMemoryTokenStore()) -> (places: LivePlacesService, auth: LiveAuthService, session: SessionManager) {
    let publicClient = LiveServices.makeClient(environment: testEnvironment, transport: transport, middlewares: [])
    let session = SessionManager(client: publicClient, tokenStore: store, clientLabel: "tests")
    let client = LiveServices.makeClient(environment: testEnvironment, transport: transport, middlewares: [BearerAuthMiddleware(session: session)])
    session.attachAuthenticatedClient(client)
    return (LivePlacesService(client: client), LiveAuthService(session: session), session)
}

// MARK: - Contract copy

@Suite("Contract v0 copy")
struct ContractCopyTests {
    @Test("APIClient/openapi.json matches accesslens-backend/packages/contracts/openapi.json (run scripts/sync-openapi.sh)")
    func copyIsInSync() throws {
        // Simulator test processes can read the Mac's file system, so the repository is reachable from #filePath.
        let testFile = URL(fileURLWithPath: #filePath)
        let kit = testFile.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let copy = kit.appending(path: "Sources/APIClient/openapi.json")
        let source = kit.deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "accesslens-backend/packages/contracts/openapi.json")
        let copyData = try Data(contentsOf: copy)
        let sourceData = try Data(contentsOf: source)
        #expect(copyData == sourceData, "Contract copy is stale: run accesslens-app/scripts/sync-openapi.sh")
    }
}

// MARK: - Recorded responses through the generated client

@Suite("Places over the generated client")
struct LivePlacesTests {
    @Test("Recorded place list (local API, 2026-11-27) decodes through the generated types and maps to Domain")
    func recordedList() async throws {
        let list = try Recorded.data("places-list.recorded")
        let transport = StubTransport { op, _, _ in
            switch op {
            case "createGuestSession": (201, json, Recorded.guestSession(access: "access-1"))
            case "listPlaces": (200, json, list)
            default: (500, problemJSON, Recorded.problem(code: "internal_error", status: 500))
            }
        }
        let live = makeLive(transport: transport)
        let area = BoundingBox(minLon: 25.6, minLat: 35.8, maxLon: 44.9, maxLat: 42.2)
        let result = try await live.places.places(in: area)

        #expect(result.truncated == false)
        let place = try #require(result.items.first)
        #expect(place.isFixture, "FX-01 must arrive flagged so the UI shows the Demo fixture label")
        #expect(place.category == .education)
        #expect(place.location == Coordinate(lat: 40.85, lon: 28.85))
        #expect(place.evidence == EvidenceSummary(publishedObservations: 0, checkpointsWithEvidence: 0, lastObservedAt: nil))

        let listCall = try #require(transport.sent.first { $0.operationID == "listPlaces" })
        #expect(listCall.path.hasPrefix("/v1/places?"))
        #expect(listCall.path.contains("bbox=25.6,35.8,44.9,42.2") || listCall.path.contains("bbox=25.6%2C35.8%2C44.9%2C42.2"))
        #expect(listCall.authorization == "Bearer access-1")
    }

    @Test("Recorded place detail decodes, including null locations and floor references")
    func recordedDetail() async throws {
        let detail = try Recorded.data("place-detail.recorded")
        let transport = StubTransport { op, _, _ in
            op == "createGuestSession" ? (201, json, Recorded.guestSession(access: "a")) : (200, json, detail)
        }
        let live = makeLive(transport: transport)
        let place = try await live.places.place(id: UUID(uuidString: "e8c85cf1-57ab-856b-bc34-2c197ae0461b")!)
        #expect(place.isFixture)
        #expect(place.floors.map(\.levelIndex) == [0, 1, 2])
        #expect(place.checkpoints.count == 6)
        #expect(place.checkpoints.allSatisfy { $0.isFixture })
        let entrance = try #require(place.checkpoints.first { $0.isPrimaryEntrance })
        #expect(entrance.type == .entrance)
        #expect(entrance.location == Coordinate(lat: 40.8502, lon: 28.85))
        #expect(place.checkpoints.first { $0.type == .seatingArea }?.location == nil)
        #expect(place.lastUpdatedAt != nil)
        #expect(transport.sent.last?.path == "/v1/places/e8c85cf1-57ab-856b-bc34-2c197ae0461b")
    }

    @Test("Recorded validation problem maps to a non-retryable domain error")
    func problemMapping() async throws {
        let problem = try Recorded.data("problem-validation.recorded")
        let transport = StubTransport { op, _, _ in
            op == "createGuestSession" ? (201, json, Recorded.guestSession(access: "a")) : (400, problemJSON, problem)
        }
        let live = makeLive(transport: transport)
        await #expect(throws: DomainError.server(code: "validation_failed", retryable: false, requestId: "01a21dd5-b014-7de4-9f96-ee347fc71d32")) {
            try await live.places.places(in: BoundingBox(minLon: 1, minLat: 2, maxLon: 3, maxLat: 4))
        }
    }

    @Test("Unreachable host maps to .unreachable")
    func unreachable() async {
        let transport = StubTransport { _, _, _ in throw URLError(.cannotConnectToHost) }
        let live = makeLive(transport: transport)
        await #expect(throws: DomainError.unreachable) {
            try await live.places.places(in: BoundingBox(minLon: 1, minLat: 2, maxLon: 3, maxLat: 4))
        }
    }
}

// MARK: - Session and auth middleware

@Suite("Session and bearer middleware")
struct SessionTests {
    @Test("First launch creates a guest session, stores it and reuses it")
    func guestBootstrap() async throws {
        let store = InMemoryTokenStore()
        let transport = StubTransport { op, _, _ in
            switch op {
            case "createGuestSession": (201, json, Recorded.guestSession(access: "access-1"))
            case "getMe": (200, json, #"{"id":"01a21dd5-afaa-75e8-a3db-ffba89e489c6","kind":"guest","role":"viewer","displayHandle":null}"#.data(using: .utf8)!)
            default: (200, json, try Recorded.data("places-list.recorded"))
            }
        }
        let live = makeLive(transport: transport, store: store)
        let user = try await live.auth.ensureSession()
        #expect(user.kind == "guest")
        #expect(user.role == .viewer)
        #expect(try store.load()?.accessToken == "access-1")
        _ = try await live.places.places(in: BoundingBox(minLon: 1, minLat: 2, maxLon: 3, maxLat: 4))
        _ = try await live.auth.ensureSession()
        #expect(transport.count("createGuestSession") == 1)
        #expect(transport.count("getMe") == 1, "user is cached after the first lookup")
        // Public endpoints never carry a bearer token.
        #expect(transport.sent.first { $0.operationID == "createGuestSession" }?.authorization == nil)
    }

    @Test("A 401 triggers exactly one refresh and one retry, shared by concurrent requests")
    func singleFlightRefresh() async throws {
        let store = InMemoryTokenStore(tokens: TokenPair(accessToken: "stale", accessTokenExpiresAt: .now.addingTimeInterval(600), refreshToken: "refresh-1"))
        let list = try Recorded.data("places-list.recorded")
        let transport = StubTransport { op, request, body in
            switch op {
            case "refreshSession":
                let sent = try JSONSerialization.jsonObject(with: body ?? Data()) as? [String: String]
                #expect(sent?["refreshToken"] == "refresh-1")
                try await Task.sleep(for: .milliseconds(50)) // keep the refresh in flight while others arrive
                return (200, json, Recorded.tokenPair(access: "fresh", refresh: "refresh-2"))
            case "listPlaces":
                return request.headerFields[.authorization] == "Bearer fresh"
                    ? (200, json, list)
                    : (401, problemJSON, Recorded.problem(code: "unauthorized", status: 401))
            default:
                return (500, problemJSON, Recorded.problem(code: "internal_error", status: 500))
            }
        }
        let live = makeLive(transport: transport, store: store)
        let area = BoundingBox(minLon: 1, minLat: 2, maxLon: 3, maxLat: 4)
        try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<4 { group.addTask { try await live.places.places(in: area).items.count } }
            for try await count in group { #expect(count == 1) }
        }
        #expect(transport.count("refreshSession") == 1)
        #expect(transport.count("createGuestSession") == 0)
        #expect(try store.load()?.refreshToken == "refresh-2")
        #expect(transport.sent.filter { $0.operationID == "listPlaces" && $0.authorization == "Bearer fresh" }.count == 4)
    }

    @Test("A rejected refresh token falls back to a new guest session")
    func refreshRejectedStartsNewGuest() async throws {
        let store = InMemoryTokenStore(tokens: TokenPair(accessToken: "old", accessTokenExpiresAt: .now.addingTimeInterval(-60), refreshToken: "reused"))
        let transport = StubTransport { op, request, _ in
            switch op {
            case "refreshSession": (401, problemJSON, Recorded.problem(code: "unauthorized", status: 401))
            case "createGuestSession": (201, json, Recorded.guestSession(access: "new-guest", refresh: "refresh-new"))
            default: request.headerFields[.authorization] == "Bearer new-guest"
                ? (200, json, try Recorded.data("places-list.recorded"))
                : (401, problemJSON, Recorded.problem(code: "unauthorized", status: 401))
            }
        }
        let live = makeLive(transport: transport, store: store)
        let result = try await live.places.places(in: BoundingBox(minLon: 1, minLat: 2, maxLon: 3, maxLat: 4))
        #expect(result.items.count == 1)
        #expect(transport.count("refreshSession") == 1)
        #expect(transport.count("createGuestSession") == 1)
        #expect(try store.load()?.refreshToken == "refresh-new")
    }

    @Test("A request that is still 401 after one renewal surfaces .unauthorized (no retry loop)")
    func noRetryLoop() async throws {
        let transport = StubTransport { op, _, _ in
            op == "createGuestSession"
                ? (201, json, Recorded.guestSession(access: "g\(UUID().uuidString)"))
                : (401, problemJSON, Recorded.problem(code: "unauthorized", status: 401))
        }
        let live = makeLive(transport: transport)
        await #expect(throws: DomainError.unauthorized) {
            try await live.places.places(in: BoundingBox(minLon: 1, minLat: 2, maxLon: 3, maxLat: 4))
        }
        #expect(transport.count("listPlaces") == 2)
    }
}

@Suite("Token store")
struct TokenStoreTests {
    @Test("In-memory store round-trips and clears")
    func inMemory() throws {
        let store = InMemoryTokenStore()
        #expect(try store.load() == nil)
        let pair = TokenPair(accessToken: "a", accessTokenExpiresAt: Date(timeIntervalSince1970: 1_800_000_000), refreshToken: "r")
        try store.save(pair)
        #expect(try store.load() == pair)
        try store.clear()
        #expect(try store.load() == nil)
    }

    @Test("Live services are built for http(s) base URLs")
    func liveServices() {
        #expect(LiveServices.makeServices(environment: testEnvironment, tokenStore: InMemoryTokenStore()) != nil)
        #expect(LiveServices.makeServices(environment: APIEnvironment(baseURL: URL(string: "file:///tmp")!), tokenStore: InMemoryTokenStore()) == nil)
    }
}
