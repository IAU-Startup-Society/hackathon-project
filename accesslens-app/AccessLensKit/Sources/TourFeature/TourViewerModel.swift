import Domain
import Foundation
import Observation
import UIKit

/// Loads node images. Tour media URLs are pre-signed and public, so no bearer header is sent.
public protocol TourImageLoading: Sendable {
    func imageData(at url: URL) async throws -> Data
}

/// Why an image did not load. `expiredOrMissing` (HTTP 403/404) means the signed URL may have expired.
public enum TourImageError: Error, Equatable, Sendable {
    case expiredOrMissing
    case failed
}

public struct URLSessionTourImageLoader: TourImageLoading {
    public init() {}

    public func imageData(at url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 403 || http.statusCode == 404 { throw TourImageError.expiredOrMissing }
            guard (200..<300).contains(http.statusCode) else { throw TourImageError.failed }
        }
        return data
    }
}

@MainActor
@Observable
public final class TourViewerModel {
    public enum State: Equatable {
        case loading
        case loaded(TourDetail)
        case failed(DomainError)
    }

    public enum ImagePhase: Equatable {
        case loading
        case loaded(UIImage)
        /// Drawn on the device (fixture tours).
        case sample(index: Int)
        case failed
    }

    public private(set) var state: State
    public private(set) var currentNodeID: UUID?
    public private(set) var imagePhase: ImagePhase = .loading
    public var showsTextTour = false
    public var selectedHotspot: Hotspot?

    private let tourID: UUID
    private let service: (any ToursService)?
    private let imageLoader: any TourImageLoading
    private var imageCache: [URL: UIImage] = [:]
    private var inFlightURL: URL?
    /// Nodes whose image already triggered one automatic tour refresh (fresh signed URLs) after a 403/404.
    private var refreshedAfterImageFailure: Set<UUID> = []

    public init(tourID: UUID, service: any ToursService, imageLoader: any TourImageLoading = URLSessionTourImageLoader()) {
        self.tourID = tourID
        self.service = service
        self.imageLoader = imageLoader
        self.state = .loading
    }

    /// A tour that is already loaded (previews, tests).
    public init(tour: TourDetail, imageLoader: any TourImageLoading = URLSessionTourImageLoader()) {
        self.tourID = tour.id
        self.service = nil
        self.imageLoader = imageLoader
        self.state = .loaded(tour)
        self.currentNodeID = tour.startNode?.id
    }

    public var tour: TourDetail? {
        if case .loaded(let tour) = state { return tour }
        return nil
    }

    public var currentNode: TourNode? {
        guard let tour else { return nil }
        return currentNodeID.flatMap(tour.node(id:)) ?? tour.startNode
    }

    /// Loads (or reloads) the tour. Keeps the current stop when it still exists.
    public func load() async {
        guard let service else {
            await loadCurrentImage()
            return
        }
        if tour == nil { state = .loading }
        do {
            let tour = try await service.tour(id: tourID)
            state = .loaded(tour)
            if currentNodeID.flatMap(tour.node(id:)) == nil { currentNodeID = tour.startNode?.id }
            await loadCurrentImage()
        } catch is CancellationError {
            return
        } catch let error as DomainError {
            if tour == nil { state = .failed(error) } else { imagePhase = .failed }
        } catch {
            if tour == nil { state = .failed(.server(code: "internal_error", retryable: true, requestId: nil)) } else { imagePhase = .failed }
        }
    }

    /// Moves to the stop a link points to. Returns false if the target is not in the tour.
    @discardableResult
    public func follow(_ link: TourLink) -> Bool {
        show(nodeID: link.toNodeID)
    }

    @discardableResult
    public func show(nodeID: UUID) -> Bool {
        guard let tour, let node = tour.node(id: nodeID) else { return false }
        currentNodeID = node.id
        selectedHotspot = nil
        imagePhase = Self.immediatePhase(for: node, cache: imageCache)
        return true
    }

    /// Retry after an image failure: fetch the tour again (fresh signed URLs), then the image.
    public func retryImage() async {
        imagePhase = .loading
        if service != nil { await load() } else { await loadCurrentImage() }
    }

    public func loadCurrentImage() async {
        guard let node = currentNode else { return }
        switch node.image {
        case .sample(let index):
            imagePhase = .sample(index: index)
        case .remote(let url, _, _, _):
            if let cached = imageCache[url] {
                imagePhase = .loaded(cached)
                return
            }
            guard inFlightURL != url else { return }
            inFlightURL = url
            defer { if inFlightURL == url { inFlightURL = nil } }
            imagePhase = .loading
            do {
                let data = try await imageLoader.imageData(at: url)
                guard currentNodeID == node.id || currentNodeID == nil else { return }
                guard let image = UIImage(data: data) else {
                    imagePhase = .failed
                    return
                }
                imageCache[url] = image
                imagePhase = .loaded(image)
            } catch is CancellationError {
                return
            } catch TourImageError.expiredOrMissing where service != nil && !refreshedAfterImageFailure.contains(node.id) {
                // The signed URL may have expired: re-fetch the tour once before showing Retry.
                refreshedAfterImageFailure.insert(node.id)
                inFlightURL = nil
                await load()
            } catch {
                guard currentNodeID == node.id || currentNodeID == nil else { return }
                imagePhase = .failed
            }
        }
    }

    private static func immediatePhase(for node: TourNode, cache: [URL: UIImage]) -> ImagePhase {
        switch node.image {
        case .sample(let index): .sample(index: index)
        case .remote(let url, _, _, _): cache[url].map(ImagePhase.loaded) ?? .loading
        }
    }
}
