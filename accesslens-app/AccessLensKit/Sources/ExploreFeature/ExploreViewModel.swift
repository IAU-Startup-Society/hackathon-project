import Domain
import Foundation
import Observation

@MainActor
@Observable
public final class ExploreViewModel {
    public enum State: Equatable {
        case idle
        case loading
        case empty
        case loaded([PlaceSummary], truncated: Bool)
        case failed(DomainError)
    }

    public private(set) var state: State = .idle
    private let service: any PlacesService
    private let area: BoundingBox

    public init(service: any PlacesService, area: BoundingBox) {
        self.service = service
        self.area = area
    }

    /// Loads places for the configured area. Keeps showing loaded results while a refresh is in flight.
    public func load() async {
        if case .loaded = state {} else { state = .loading }
        do {
            let list = try await service.places(in: area)
            state = list.items.isEmpty ? .empty : .loaded(list.items, truncated: list.truncated)
        } catch is CancellationError {
            if state == .loading { state = .idle }
        } catch let error as DomainError {
            state = .failed(error)
        } catch {
            state = .failed(.server(code: "internal_error", retryable: true, requestId: nil))
        }
    }
}
