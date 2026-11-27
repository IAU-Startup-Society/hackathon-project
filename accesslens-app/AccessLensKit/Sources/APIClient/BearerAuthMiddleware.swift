import Foundation
import HTTPTypes
import OpenAPIRuntime

/// Adds `Authorization: Bearer <access token>` (the generator does not implement `securitySchemes`, 07 §7).
/// On a 401 it renews the token once (single-flight in `SessionManager`) and retries the request once.
struct BearerAuthMiddleware: ClientMiddleware {
    /// Operations that must not carry a bearer token (contract v0 README: public endpoints).
    static let publicOperations: Set<String> = ["getHealth", "getReadiness", "createGuestSession", "refreshSession"]
    /// Upper bound for buffering a request body so it can be replayed (keyframes are ≤ 1.5 MB).
    static let maxReplayableBodyBytes = 4 * 1024 * 1024

    let session: SessionManager

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        guard !Self.publicOperations.contains(operationID) else {
            return try await next(request, body, baseURL)
        }
        // Buffer the body once so a retry can resend it.
        let bytes: Data? = if let body { try await Data(collecting: body, upTo: Self.maxReplayableBodyBytes) } else { nil }
        func send(_ token: String) async throws -> (HTTPResponse, HTTPBody?) {
            var authorized = request
            authorized.headerFields[.authorization] = "Bearer \(token)"
            return try await next(authorized, bytes.map { HTTPBody($0) }, baseURL)
        }

        let token = try await session.validAccessToken()
        let first = try await send(token)
        guard first.0.status == .unauthorized else { return first }
        let renewed = try await session.accessTokenAfterUnauthorized(rejected: token)
        return try await send(renewed)
    }
}
