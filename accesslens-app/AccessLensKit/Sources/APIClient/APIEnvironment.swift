import Domain
import Foundation
import OpenAPIRuntime
import OpenAPIURLSession

/// Where the app talks to. Built by the app target from `API_BASE_URL` (xcconfig → Info.plist).
public struct APIEnvironment: Sendable, Equatable {
    /// Server root, e.g. `https://abc.trycloudflare.com`. Contract v0 paths already include `/v1`
    /// (OpenAPI `servers: [{ url: "/" }]`), so this is only scheme + host (+ port).
    public let baseURL: URL

    public init(baseURL: URL) {
        self.baseURL = baseURL
    }
}

/// Composition root for live services backed by the generated contract v0 client.
public enum LiveServices {
    public static func makeServices(
        environment: APIEnvironment,
        tokenStore: any TokenStore,
        clientLabel: String = "ios"
    ) -> (places: any PlacesService, auth: any AuthService)? {
        guard let scheme = environment.baseURL.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        let transport = URLSessionTransport()
        // Public endpoints (guest, refresh) go through a client without the auth middleware.
        let publicClient = makeClient(environment: environment, transport: transport, middlewares: [])
        let session = SessionManager(client: publicClient, tokenStore: tokenStore, clientLabel: clientLabel)
        let client = makeClient(environment: environment, transport: transport, middlewares: [BearerAuthMiddleware(session: session)])
        session.attachAuthenticatedClient(client)
        return (LivePlacesService(client: client), LiveAuthService(session: session))
    }

    static func makeClient(environment: APIEnvironment, transport: any ClientTransport, middlewares: [any ClientMiddleware]) -> Client {
        Client(
            serverURL: environment.baseURL,
            // The API emits RFC 3339 timestamps with milliseconds.
            configuration: Configuration(dateTranscoder: .iso8601WithFractionalSeconds),
            transport: transport,
            middlewares: middlewares
        )
    }
}
