import Domain
import Foundation

/// `SuitabilityService` over the contract (`evaluateSuitability`, `queryPlaces`, `searchPlaces`, `listPlaceReviews`).
/// The profile travels only in request bodies; it is never logged here (ADR-014).
struct LiveSuitabilityService: SuitabilityService {
    /// Contract maximum for `POST /v1/places/query` `limit`.
    static let queryLimit = 500
    static let searchLimit = 20
    let client: Client

    func evaluate(placeIDs: [UUID], profile: NeedsProfileBody, asOf: Date?) async throws -> SuitabilityEvaluation {
        let request = Components.Schemas.EvaluateSuitabilityRequest(
            placeIds: placeIDs.map { $0.uuidString.lowercased() },
            profile: try Mapping.profile(profile),
            asOf: asOf
        )
        let output = try await APIErrorMapper.perform { try await client.evaluateSuitability(body: .json(request)) }
        switch output {
        case .ok(let ok): return try Mapping.evaluation(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }

    func query(area: BoundingBox, profile: NeedsProfileBody, categories: [PlaceCategory]?) async throws -> PlaceList {
        let request = Components.Schemas.QueryPlacesRequest(
            area: .init(bbox: Mapping.bbox(area)),
            categories: categories?.compactMap { Components.Schemas.PlaceCategory(rawValue: $0.rawValue) },
            profile: try Mapping.profile(profile),
            limit: Self.queryLimit
        )
        let output = try await APIErrorMapper.perform { try await client.queryPlaces(body: .json(request)) }
        switch output {
        case .ok(let ok): return Mapping.personalPlaceList(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }

    func search(_ text: String, near: Coordinate?) async throws -> PlaceList {
        let q = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        let posix = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...6)).grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX"))
        let nearValue = near.map { "\($0.lat.formatted(posix)),\($0.lon.formatted(posix))" }
        let output = try await APIErrorMapper.perform {
            try await client.searchPlaces(query: .init(q: q, near: nearValue, limit: Self.searchLimit))
        }
        switch output {
        case .ok(let ok): return Mapping.placeList(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }

    func reviews(placeID: UUID) async throws -> ReviewList {
        let output = try await APIErrorMapper.perform {
            try await client.listPlaceReviews(path: .init(placeId: placeID.uuidString.lowercased()), query: .init(limit: 20))
        }
        switch output {
        case .ok(let ok): return Mapping.reviewList(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .notFound(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 404)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }
}

extension LiveServices {
    /// A live suitability service on the same authenticated client (and guest session) as a places service returned
    /// by `makeServices`. Returns nil for any other places service (e.g. a fake).
    public static func makeSuitabilityService(sharingClientOf places: any PlacesService) -> (any SuitabilityService)? {
        guard let live = places as? LivePlacesService else { return nil }
        return LiveSuitabilityService(client: live.client)
    }
}
