import Foundation
import simd

/// One world marker. Several observations of the same feature type close together share a marker (09 §3.5).
public struct Marker: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let featureType: String
    /// Observations shown by this marker; the first one created it (its id names the `ARAnchor`).
    public internal(set) var observationIds: [UUID]
    public let method: PlacementMethod
    /// World position, refined as ARKit updates the anchor.
    public internal(set) var position: SIMD3<Float>
}

/// Result of adding a placement to the markers.
public enum MarkerOutcome: Sendable, Equatable {
    /// A new marker was created.
    case added(markerId: UUID)
    /// The observation joined an existing marker of the same type within the merge radius.
    case merged(markerId: UUID)

    public var markerId: UUID {
        switch self {
        case .added(let id), .merged(let id): id
        }
    }
}

/// Dedupe and limit rules for markers (09 §3.5), without RealityKit.
public struct MarkerRegistry: Sendable, Equatable {
    public static let mergeRadius: Float = 0.75
    public static let maximumMarkers = 20

    public private(set) var markers: [Marker] = []
    public var mergeRadius: Float
    public var maximumMarkers: Int

    public init(mergeRadius: Float = MarkerRegistry.mergeRadius, maximumMarkers: Int = MarkerRegistry.maximumMarkers) {
        self.mergeRadius = mergeRadius
        self.maximumMarkers = maximumMarkers
    }

    public func marker(id: UUID) -> Marker? { markers.first { $0.id == id } }
    public func marker(containing observationId: UUID) -> Marker? { markers.first { $0.observationIds.contains(observationId) } }

    /// Adds a placement. An observation that already has a marker is moved (removed first), so re-placing with a
    /// tap works. Merges into the nearest marker of the same feature type within `mergeRadius`; otherwise adds a
    /// marker unless `maximumMarkers` is reached.
    /// - Returns: the outcome and, when the observation left a marker that is now empty, that marker's id.
    public mutating func insert(
        observationId: UUID,
        featureType: String,
        position: SIMD3<Float>,
        method: PlacementMethod,
        newMarkerId: UUID = UUID()
    ) -> (outcome: Result<MarkerOutcome, NotPlacedReason>, emptied: UUID?) {
        let emptied = remove(observationId: observationId)
        let candidate = markers.enumerated()
            .filter { $0.element.featureType == featureType && simd_distance($0.element.position, position) <= mergeRadius }
            .min { simd_distance($0.element.position, position) < simd_distance($1.element.position, position) }
        if let (index, marker) = candidate {
            markers[index].observationIds.append(observationId)
            return (.success(.merged(markerId: marker.id)), emptied)
        }
        guard markers.count < maximumMarkers else { return (.failure(.markerLimitReached), emptied) }
        markers.append(Marker(id: newMarkerId, featureType: featureType, observationIds: [observationId], method: method, position: position))
        return (.success(.added(markerId: newMarkerId)), emptied)
    }

    /// Removes an observation (finding rejected). Returns the marker id if that marker became empty and was removed.
    @discardableResult
    public mutating func remove(observationId: UUID) -> UUID? {
        guard let index = markers.firstIndex(where: { $0.observationIds.contains(observationId) }) else { return nil }
        markers[index].observationIds.removeAll { $0 == observationId }
        guard markers[index].observationIds.isEmpty else { return nil }
        return markers.remove(at: index).id
    }

    public mutating func updatePosition(markerId: UUID, to position: SIMD3<Float>) {
        guard let index = markers.firstIndex(where: { $0.id == markerId }) else { return }
        markers[index].position = position
    }

    public mutating func removeAll() { markers.removeAll() }
}
