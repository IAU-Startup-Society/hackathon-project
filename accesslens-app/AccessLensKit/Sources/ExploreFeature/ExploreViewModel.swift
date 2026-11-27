import CoreLocation
import Domain
import Foundation
import Observation

/// Explore state (04 §5.3): places in the visible area — personalised with the active profile when there is one —
/// plus search. Errors keep the last results and show a retry banner (04 §4).
@MainActor
@Observable
public final class ExploreViewModel {
    /// At most this many pins are drawn (Phase 03 decision); the rest need zooming in.
    public static let pinLimit = 200

    public private(set) var places: [PlaceSummary] = []
    /// The server or the pin limit cut the list.
    public private(set) var truncated = false
    public private(set) var isLoading = false
    public private(set) var hasLoaded = false
    /// Last load error; results from before the error stay visible.
    public private(set) var error: DomainError?
    /// Whether `places` carry personal statuses (an active profile was sent).
    public private(set) var isPersonalized = false

    public private(set) var searchResults: [PlaceSummary]?
    public private(set) var isSearching = false
    public private(set) var searchError: DomainError?

    private let placesService: any PlacesService
    private let suitabilityService: any SuitabilityService
    @ObservationIgnored private var lastRequest: (area: BoundingBox, profile: NeedsProfileBody?)?

    public init(placesService: any PlacesService, suitabilityService: any SuitabilityService) {
        self.placesService = placesService
        self.suitabilityService = suitabilityService
    }

    /// Loads places for a map area. With a profile: `POST /v1/places/query`; without: the plain list.
    public func load(area: BoundingBox, profile: NeedsProfileBody?) async {
        lastRequest = (area, profile)
        isLoading = true
        defer { isLoading = false }
        do {
            let list: PlaceList = if let profile {
                try await suitabilityService.query(area: area, profile: profile, categories: nil)
            } else {
                try await placesService.places(in: area)
            }
            try Task.checkCancellation()
            places = Array(list.items.prefix(Self.pinLimit))
            truncated = list.truncated || list.items.count > Self.pinLimit
            isPersonalized = profile != nil
            error = nil
            hasLoaded = true
        } catch is CancellationError {
            // A newer viewport replaced this request.
        } catch DomainError.cancelled {
        } catch let error as DomainError {
            self.error = error
            hasLoaded = true
        } catch {
            self.error = .server(code: "internal_error", retryable: true, requestId: nil)
            hasLoaded = true
        }
    }

    /// Repeats the last request (Retry banner).
    public func retry() async {
        guard let lastRequest else { return }
        await load(area: lastRequest.area, profile: lastRequest.profile)
    }

    public func search(_ text: String, near: Coordinate?) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { clearSearch(); return }
        isSearching = true
        defer { isSearching = false }
        do {
            searchResults = try await suitabilityService.search(query, near: near).items
            searchError = nil
        } catch is CancellationError {
        } catch let error as DomainError {
            searchError = error
        } catch {
            searchError = .server(code: "internal_error", retryable: true, requestId: nil)
        }
    }

    public func clearSearch() {
        searchResults = nil
        searchError = nil
    }

    public func place(id: UUID?) -> PlaceSummary? {
        guard let id else { return nil }
        return places.first { $0.id == id } ?? searchResults?.first { $0.id == id }
    }

    /// List order (04 §5.3): by distance when the location is known, otherwise by name.
    public static func sorted(_ places: [PlaceSummary], from location: Coordinate?) -> [PlaceSummary] {
        guard let location else {
            return places.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return places.sorted { distance(from: location, to: $0.location) < distance(from: location, to: $1.location) }
    }

    public static func distance(from a: Coordinate, to b: Coordinate) -> CLLocationDistance {
        CLLocation(latitude: a.lat, longitude: a.lon).distance(from: CLLocation(latitude: b.lat, longitude: b.lon))
    }
}

extension BoundingBox {
    /// Box around a centre with the given span in degrees, clamped to valid coordinates.
    public init(center: Coordinate, latitudeDelta: Double, longitudeDelta: Double) {
        self.init(
            minLon: max(-180, center.lon - longitudeDelta / 2), minLat: max(-90, center.lat - latitudeDelta / 2),
            maxLon: min(180, center.lon + longitudeDelta / 2), maxLat: min(90, center.lat + latitudeDelta / 2)
        )
    }
}
