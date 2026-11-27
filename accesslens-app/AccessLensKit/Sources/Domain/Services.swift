import Foundation

/// Errors surfaced to features. The API's RFC 9457 problem `code` is preserved for mapping and logs.
public enum DomainError: Error, Equatable, Sendable {
    case offline
    /// The API host could not be reached (wrong URL, tunnel down, server stopped).
    case unreachable
    case cancelled
    case unauthorized
    case notFound
    case rateLimited(retryAfterSeconds: Int?)
    case server(code: String, retryable: Bool, requestId: String?)
    case notConnected
    case decoding(String)

    public var isRetryable: Bool {
        switch self {
        case .offline, .unreachable, .rateLimited, .notConnected: true
        case .cancelled: false
        case .server(_, let retryable, _): retryable
        case .unauthorized, .notFound, .decoding: false
        }
    }
}

/// Places read access. Live implementation: APIClient (generated OpenAPI client, Phase 01 part 2).
public protocol PlacesService: Sendable {
    func places(in area: BoundingBox) async throws -> PlaceList
    func place(id: UUID) async throws -> PlaceDetail
}

/// Session management. First launch creates a guest session silently (phase-01 §5).
public protocol AuthService: Sendable {
    /// Returns the current user, creating a guest session if no valid tokens exist.
    func ensureSession() async throws -> CurrentUser
    func signOut() async
}
