import Domain
import Foundation

/// `PlacesService` over contract v0 (`listPlaces`, `getPlace`).
struct LivePlacesService: PlacesService {
    /// Contract maximum for `limit` (1–500).
    static let pageLimit = 500
    let client: Client

    func places(in area: BoundingBox) async throws -> PlaceList {
        let output = try await APIErrorMapper.perform {
            try await client.listPlaces(query: .init(bbox: area.queryValue, limit: Self.pageLimit))
        }
        switch output {
        case .ok(let ok): return Mapping.placeList(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }

    func place(id: UUID) async throws -> PlaceDetail {
        let output = try await APIErrorMapper.perform {
            try await client.getPlace(path: .init(placeId: id.uuidString.lowercased()))
        }
        switch output {
        case .ok(let ok): return Mapping.placeDetail(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .notFound(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 404)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }
}

/// `AuthService` backed by `SessionManager`: the first call creates a guest session and stores it in the Keychain.
struct LiveAuthService: AuthService {
    let session: SessionManager

    func ensureSession() async throws -> CurrentUser {
        try await session.currentUser()
    }

    func signOut() async {
        await session.signOut()
    }
}
