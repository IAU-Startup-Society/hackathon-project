import Domain
import Foundation
import Observation

/// Place page state (04 §5.4): general detail, the personal result for the active profile, and reviews.
/// The personal result is re-evaluated whenever the active profile changes.
@MainActor
@Observable
public final class PlaceDetailModel {
    public enum DetailState: Equatable {
        case loading
        case loaded(PlaceDetail)
        case failed(DomainError)
    }

    public enum ResultState: Equatable {
        /// No active profile: the page prompts to set up needs.
        case noProfile
        case loading
        case loaded(SuitabilityResult)
        case failed(DomainError)
    }

    public let placeID: UUID
    public private(set) var detail: DetailState = .loading
    public private(set) var result: ResultState = .noProfile
    public private(set) var reviews: ReviewList?
    /// Text to announce after a re-evaluation changed the status (set once per change).
    public private(set) var announcement: SuitabilityStatus?

    private let placesService: any PlacesService
    private let suitabilityService: any SuitabilityService
    @ObservationIgnored private var lastProfile: NeedsProfileBody?
    @ObservationIgnored private var hasEvaluated = false

    public init(placeID: UUID, placesService: any PlacesService, suitabilityService: any SuitabilityService) {
        self.placeID = placeID
        self.placesService = placesService
        self.suitabilityService = suitabilityService
    }

    public func loadDetail() async {
        if case .loaded = detail {} else { detail = .loading }
        do {
            detail = .loaded(try await placesService.place(id: placeID))
        } catch is CancellationError {
        } catch let error as DomainError {
            if error != .cancelled { detail = .failed(error) }
        } catch {
            detail = .failed(.server(code: "internal_error", retryable: true, requestId: nil))
        }
    }

    public func loadReviews() async {
        reviews = try? await suitabilityService.reviews(placeID: placeID)
    }

    /// Evaluates the place for `profile` (nil → no personal result).
    public func evaluate(profile: NeedsProfileBody?) async {
        lastProfile = profile
        guard let profile else {
            result = .noProfile
            return
        }
        let previous: SuitabilityStatus? = if case .loaded(let r) = result { r.status } else { nil }
        if case .loaded = result {} else { result = .loading }
        do {
            let evaluation = try await suitabilityService.evaluate(placeIDs: [placeID], profile: profile, asOf: nil)
            try Task.checkCancellation()
            if let found = evaluation.results.first(where: { $0.placeID == placeID }) {
                result = .loaded(found)
                if hasEvaluated, let previous, previous != found.status { announcement = found.status }
                else if hasEvaluated, previous == nil { announcement = found.status }
            } else {
                result = .failed(.notFound)
            }
            hasEvaluated = true
        } catch is CancellationError {
        } catch let error as DomainError {
            if error != .cancelled { result = .failed(error) }
        } catch {
            result = .failed(.server(code: "internal_error", retryable: true, requestId: nil))
        }
    }

    public func retryEvaluation() async {
        await evaluate(profile: lastProfile)
    }

    public func clearAnnouncement() { announcement = nil }
}
