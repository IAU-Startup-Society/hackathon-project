import Domain
import Foundation

/// `ToursService` over the tour contract (`listPlaceTours`, `getTour`).
struct LiveToursService: ToursService {
    let client: Client
    /// Media URLs in tour responses are path-absolute and relative to the API base URL.
    let baseURL: URL

    func tours(placeID: UUID) async throws -> [TourSummary] {
        let output = try await APIErrorMapper.perform {
            try await client.listPlaceTours(path: .init(placeId: placeID.uuidString.lowercased()))
        }
        switch output {
        case .ok(let ok): return Mapping.tourList(try ok.body.json)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .notFound(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 404)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }

    func tour(id: UUID) async throws -> TourDetail {
        let output = try await APIErrorMapper.perform {
            try await client.getTour(path: .init(tourId: id.uuidString.lowercased()))
        }
        switch output {
        case .ok(let ok): return Mapping.tourDetail(try ok.body.json, baseURL: baseURL)
        case .badRequest(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 400)
        case .unauthorized(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 401)
        case .notFound(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 404)
        case .tooManyRequests(let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: 429)
        case .default(let status, let r): throw APIErrorMapper.domainError(try? r.body.applicationProblemJson, status: status)
        }
    }
}

extension LiveServices {
    /// A live tours service on the same authenticated client — and so the same guest session — as a
    /// places service returned by `makeServices`. Returns nil for any other places service (e.g. a fake).
    public static func makeToursService(environment: APIEnvironment, sharingClientOf places: any PlacesService) -> (any ToursService)? {
        guard let live = places as? LivePlacesService else { return nil }
        return LiveToursService(client: live.client, baseURL: environment.baseURL)
    }
}
