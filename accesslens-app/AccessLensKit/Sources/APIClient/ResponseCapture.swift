import Domain
import Foundation
import HTTPTypes
import OpenAPIRuntime

/// Keeps the raw status, `Retry-After` and body of the last response of a call made inside `ResponseCapture.run`.
///
/// Why: the generated client drops what the contract does not model — `Retry-After` on 429/503 (07 §3.3) and the
/// `candidates[]` extension of a `409 possible_duplicate` problem (ADR-021) — and a strict generated enum would fail
/// on a newly added value (e.g. `PublishSkip.code`). Lens services read those from here.
final class CapturedResponse: @unchecked Sendable {
    private let lock = NSLock()
    private var _status: Int?
    private var _retryAfter: String?
    private var _body: Data?

    var status: Int? { lock.withLock { _status } }
    var retryAfter: String? { lock.withLock { _retryAfter } }
    var body: Data? { lock.withLock { _body } }

    func record(status: Int, retryAfter: String?, body: Data?) {
        lock.withLock {
            _status = status
            _retryAfter = retryAfter
            _body = body
        }
    }

    /// Seconds from a delta-seconds `Retry-After` (the API never sends an HTTP date).
    var retryAfterSeconds: Int? { retryAfter.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } }

    /// The problem body, decoded leniently (extra members such as `candidates` are kept).
    var problem: RawProblem? {
        guard let body else { return nil }
        return try? APIJSON.makeDecoder().decode(RawProblem.self, from: body)
    }

    /// The `DomainError` for a non-success response (07 §6), with `Retry-After` on 429.
    func domainError() -> DomainError {
        let status = status ?? 0
        let problem = problem
        if status == 429 || problem?.code == "rate_limited" { return .rateLimited(retryAfterSeconds: retryAfterSeconds) }
        if status == 401 || problem?.code == "unauthorized" { return .unauthorized }
        if problem?.code == "not_found" || (problem == nil && status == 404) { return .notFound }
        return .server(
            code: problem?.code ?? "http_\(status)",
            retryable: problem?.retryable ?? (status >= 500),
            requestId: problem?.requestId
        )
    }
}

/// RFC 9457 problem with the extensions Lens needs.
struct RawProblem: Decodable, Sendable {
    struct Candidate: Decodable, Sendable {
        struct Location: Decodable, Sendable {
            var lat: Double
            var lon: Double
        }

        var id: String
        var name: String
        var category: String
        var location: Location
        var distanceM: Double
    }

    var code: String?
    var retryable: Bool?
    var requestId: String?
    var candidates: [Candidate]?
}

enum ResponseCapture {
    @TaskLocal static var current: CapturedResponse?

    /// Runs a generated-client call with a fresh capture box; transport errors are mapped like `APIErrorMapper`,
    /// while `DomainError` and `PlaceWriteError` thrown by the caller pass through unchanged.
    static func run<T>(_ call: (CapturedResponse) async throws -> T) async throws -> T {
        let box = CapturedResponse()
        do {
            return try await $current.withValue(box) { try await call(box) }
        } catch let error as DomainError {
            throw error
        } catch let error as PlaceWriteError {
            throw error
        } catch let error as ClientError {
            throw APIErrorMapper.map(underlying: error.underlyingError)
        } catch {
            throw APIErrorMapper.map(underlying: error)
        }
    }
}

/// Buffers the response body (small JSON; ≤ 4 MB) into the task's `CapturedResponse`, then hands it on unchanged.
struct ResponseCaptureMiddleware: ClientMiddleware {
    static let maxBodyBytes = 4 * 1024 * 1024
    static let retryAfter = HTTPField.Name("Retry-After")!

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let (response, responseBody) = try await next(request, body, baseURL)
        guard let box = ResponseCapture.current else { return (response, responseBody) }
        let data: Data? = if let responseBody { try await Data(collecting: responseBody, upTo: Self.maxBodyBytes) } else { nil }
        box.record(status: response.status.code, retryAfter: response.headerFields[Self.retryAfter], body: data)
        return (response, data.map { HTTPBody($0) })
    }
}
