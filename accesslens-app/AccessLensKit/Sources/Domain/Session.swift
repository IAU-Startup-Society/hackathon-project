import Foundation

/// User role (07 §3.2). Open enum so new roles do not break older clients.
public enum UserRole: OpenEnum {
    case guest, viewer, contributor, verifier, moderator, admin
    case unknown(String)

    private static let known: [(UserRole, String)] = [
        (.guest, "guest"), (.viewer, "viewer"), (.contributor, "contributor"),
        (.verifier, "verifier"), (.moderator, "moderator"), (.admin, "admin"),
    ]

    public static func make(rawValue: String) -> UserRole {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public struct CurrentUser: Codable, Hashable, Sendable {
    public var id: UUID
    /// `guest` or a registered account kind.
    public var kind: String
    public var role: UserRole
    public var displayHandle: String?

    public init(id: UUID, kind: String, role: UserRole, displayHandle: String? = nil) {
        self.id = id
        self.kind = kind
        self.role = role
        self.displayHandle = displayHandle
    }
}

/// Access + refresh tokens kept in the Keychain (05 §3.3).
public struct TokenPair: Codable, Hashable, Sendable {
    public var accessToken: String
    public var accessTokenExpiresAt: Date
    public var refreshToken: String

    public init(accessToken: String, accessTokenExpiresAt: Date, refreshToken: String) {
        self.accessToken = accessToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
        self.refreshToken = refreshToken
    }

    /// Treat the token as expired slightly early to avoid racing the server clock.
    public func isAccessTokenExpired(now: Date = .now, leeway: TimeInterval = 30) -> Bool {
        accessTokenExpiresAt.addingTimeInterval(-leeway) <= now
    }
}
