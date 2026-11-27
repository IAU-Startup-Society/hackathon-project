import Domain
import Foundation
import OpenAPIRuntime

/// Maps transport failures and RFC 9457 problem details to `DomainError` (07 §6).
enum APIErrorMapper {
    /// Runs a generated client call, translating transport errors.
    static func perform<T>(_ call: () async throws -> T) async throws -> T {
        do {
            return try await call()
        } catch let error as DomainError {
            throw error
        } catch let error as ClientError {
            throw map(underlying: error.underlyingError)
        } catch {
            throw map(underlying: error)
        }
    }

    static func map(underlying error: any Error) -> DomainError {
        if let domain = error as? DomainError { return domain }
        if error is CancellationError { return .cancelled }
        if let url = error as? URLError {
            switch url.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                return .offline
            case .cannotConnectToHost, .cannotFindHost, .timedOut, .dnsLookupFailed, .secureConnectionFailed,
                 .appTransportSecurityRequiresSecureConnection, .badServerResponse:
                return .unreachable
            case .cancelled:
                return .cancelled
            default:
                return .unreachable
            }
        }
        if error is DecodingError { return .decoding(String(describing: error)) }
        return .server(code: "internal_error", retryable: true, requestId: nil)
    }

    static func domainError(_ problem: Components.Schemas.ProblemDetails?, status: Int) -> DomainError {
        guard let problem else {
            return status == 401 ? .unauthorized : .server(code: "http_\(status)", retryable: status >= 500, requestId: nil)
        }
        switch problem.code {
        case "unauthorized": return .unauthorized
        case "not_found": return .notFound
        case "rate_limited": return .rateLimited(retryAfterSeconds: nil)
        default: return .server(code: problem.code, retryable: problem.retryable, requestId: problem.requestId)
        }
    }
}
