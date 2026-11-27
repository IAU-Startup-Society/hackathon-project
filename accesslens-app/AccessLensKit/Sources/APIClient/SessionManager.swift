import Domain
import Foundation
import OpenAPIRuntime

/// Owns the session tokens: guest bootstrap, single-flight refresh, and recovery by a new guest session
/// when the refresh token is rejected (07 §3.1; contract v0: "refresh the access token once, then start a new
/// guest session").
final class SessionManager: @unchecked Sendable {
    private let state: State
    private let lock = NSLock()
    private var authenticatedClient: Client?

    init(client: Client, tokenStore: any TokenStore, clientLabel: String) {
        state = State(client: client, tokenStore: tokenStore, clientLabel: clientLabel)
    }

    /// The client with `BearerAuthMiddleware`, used for authenticated calls such as `getMe`.
    func attachAuthenticatedClient(_ client: Client) {
        lock.withLock { authenticatedClient = client }
    }

    func validAccessToken() async throws -> String { try await state.validAccessToken() }
    func accessTokenAfterUnauthorized(rejected: String) async throws -> String {
        try await state.accessTokenAfterUnauthorized(rejected: rejected)
    }
    func signOut() async { await state.signOut() }

    func currentUser() async throws -> CurrentUser {
        if let user = await state.cachedUser() { return user }
        _ = try await state.validAccessToken() // bootstraps a guest session when needed
        guard let client = lock.withLock({ authenticatedClient }) else { throw DomainError.notConnected }
        let output = try await APIErrorMapper.perform { try await client.getMe() }
        switch output {
        case .ok(let ok):
            let user = try Mapping.user(ok.body.json)
            await state.cache(user: user)
            return user
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }

    actor State {
        private let client: Client
        private let tokenStore: any TokenStore
        private let clientLabel: String
        private var tokens: TokenPair?
        private var loaded = false
        private var user: CurrentUser?
        private var inFlight: Task<TokenPair, any Error>?

        init(client: Client, tokenStore: any TokenStore, clientLabel: String) {
            self.client = client
            self.tokenStore = tokenStore
            self.clientLabel = clientLabel
        }

        func cachedUser() -> CurrentUser? { user }
        func cache(user: CurrentUser) { self.user = user }

        private func currentTokens() -> TokenPair? {
            if !loaded {
                tokens = try? tokenStore.load()
                loaded = true
            }
            return tokens
        }

        func validAccessToken() async throws -> String {
            if let tokens = currentTokens(), !tokens.isAccessTokenExpired() { return tokens.accessToken }
            return try await renew().accessToken
        }

        /// Called after a 401. If another request already renewed the token, reuse it; otherwise renew once.
        func accessTokenAfterUnauthorized(rejected: String) async throws -> String {
            if let tokens = currentTokens(), tokens.accessToken != rejected, !tokens.isAccessTokenExpired() {
                return tokens.accessToken
            }
            return try await renew().accessToken
        }

        func signOut() {
            inFlight?.cancel()
            inFlight = nil
            tokens = nil
            user = nil
            try? tokenStore.clear()
        }

        /// Single flight: concurrent callers await the same refresh/bootstrap task.
        private func renew() async throws -> TokenPair {
            if let inFlight { return try await inFlight.value }
            let existing = currentTokens()
            let task = Task { [client, clientLabel] () throws -> TokenPair in
                if let existing {
                    switch try await Self.refresh(client: client, refreshToken: existing.refreshToken) {
                    case .renewed(let pair): return pair
                    case .rejected: break // fall through to a new guest session
                    }
                }
                return try await Self.startGuest(client: client, clientLabel: clientLabel)
            }
            inFlight = task
            defer { inFlight = nil }
            let pair = try await task.value
            store(pair)
            return pair
        }

        private func store(_ pair: TokenPair) {
            tokens = pair
            loaded = true
            try? tokenStore.save(pair)
        }

        enum RefreshOutcome { case renewed(TokenPair), rejected }

        private static func refresh(client: Client, refreshToken: String) async throws -> RefreshOutcome {
            let output = try await APIErrorMapper.perform {
                try await client.refreshSession(body: .json(.init(refreshToken: refreshToken)))
            }
            switch output {
            case .ok(let ok):
                let body = try ok.body.json
                return .renewed(TokenPair(accessToken: body.accessToken, accessTokenExpiresAt: body.accessTokenExpiresAt, refreshToken: body.refreshToken))
            case .unauthorized, .badRequest:
                return .rejected // expired, revoked or reused refresh token
            case .tooManyRequests(let r):
                throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
            case .default(let status, let r):
                throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
            }
        }

        private static func startGuest(client: Client, clientLabel: String) async throws -> TokenPair {
            let output = try await APIErrorMapper.perform {
                try await client.createGuestSession(body: .json(.init(clientLabel: clientLabel)))
            }
            switch output {
            case .created(let created):
                let session = try created.body.json
                return TokenPair(
                    accessToken: session.accessToken,
                    accessTokenExpiresAt: session.accessTokenExpiresAt,
                    refreshToken: session.refreshToken
                )
            case .badRequest(let r):
                throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
            case .tooManyRequests(let r):
                throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
            case .default(let status, let r):
                throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
            }
        }
    }
}
