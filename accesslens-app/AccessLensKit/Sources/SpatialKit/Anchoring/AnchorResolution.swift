import Foundation
import simd

/// Outcome of turning a region hint (or a tap) into a world transform.
public enum AnchorResolution: Sendable, Equatable {
    /// World transform (identity rotation, translation at the feature) and how it was found.
    case placed(transform: simd_float4x4, method: PlacementMethod)
    case notPlaced(NotPlacedReason)

    public var method: PlacementMethod? {
        if case .placed(_, let method) = self { method } else { nil }
    }

    public var reason: NotPlacedReason? {
        if case .notPlaced(let reason) = self { reason } else { nil }
    }
}

/// What `POST /observations/{id}/anchors` needs (06 §4.5): `frame_kind = ar_session`, `frame_ref = arSessionId`.
public struct AnchorRecord: Sendable, Equatable {
    public let observationId: UUID
    public let arSessionId: UUID
    /// 4×4 column-major, metres, ARKit session world.
    public let transform: [Float]
    public let placementMethod: PlacementMethod
    /// Tracking state when the anchor was placed (contracts `TRACKING_STATES`).
    public let trackingState: TrackingStateCode
    public var frameKind: String { "ar_session" }

    public init(observationId: UUID, arSessionId: UUID, transform: simd_float4x4, placementMethod: PlacementMethod, trackingState: TrackingStateCode) {
        self.observationId = observationId
        self.arSessionId = arSessionId
        self.transform = transform.columnMajorArray
        self.placementMethod = placementMethod
        self.trackingState = trackingState
    }
}

/// Region-hint → world-anchor resolution (09 §3.3 steps 2–6, §3.4), independent of ARKit: the raycast is injected
/// so the logic is unit-tested; `AnchorResolver` supplies `ARSession` raycasts on the device.
public enum RegionAnchoring {
    /// A raycast from a world ray to the nearest surface hit (world point), or `nil`.
    public typealias Raycast = (WorldRay) -> SIMD3<Float>?

    /// Resolves a region hint from a stored keyframe.
    ///
    /// 1. Staleness (lens left, epoch changed, tracking not normal at capture, > 60 s) → `.notPlaced`.
    /// 2. Tier A (`context.depth` present): depth samples (medium/high confidence) → aggregate → `.autoDepth`.
    /// 3. Otherwise, or if depth was rejected: raycasts along the keyframe rays → aggregate → `.autoRaycast`.
    ///    When both fail, the raycast's reason is reported (or the depth reason when no raycaster is available).
    /// 4. Upright features only: if 2–3 fail, raycasts along the bottom edge of the box (floor contact) → `.autoRaycast`.
    public static func resolve(
        context: KeyframeContext,
        box: NormalizedBox,
        featureType: String,
        currentEpoch: Int,
        now: TimeInterval,
        isLensActive: Bool,
        rules: AggregationRules = .standard,
        raycast: Raycast?
    ) -> AnchorResolution {
        if let stale = context.stalenessReason(currentEpoch: currentEpoch, now: now, isLensActive: isLensActive) {
            return .notPlaced(stale)
        }
        let geometry = context.geometry
        let samples = geometry.sensorSamples(box: box, featureType: featureType)

        var depthFailure: NotPlacedReason?
        if let depth = context.depth {
            let hits = geometry.depthHits(samples: samples, depth: depth)
            switch HitAggregation.aggregate(hits: hits, geometry: geometry, box: box, rules: rules) {
            case .success(let point): return .placed(transform: SpatialMath.translation(point), method: .autoDepth)
            case .failure(let reason): depthFailure = reason
            }
        }

        guard let raycast else { return .notPlaced(depthFailure ?? .arUnavailable) }
        let hits = samples.compactMap { raycast(geometry.worldRay(sensorPixel: $0)) }
        let firstFailure: NotPlacedReason
        switch HitAggregation.aggregate(hits: hits, geometry: geometry, box: box, rules: rules) {
        case .success(let point): return .placed(transform: SpatialMath.translation(point), method: .autoRaycast)
        case .failure(let reason): firstFailure = reason
        }
        // 4. Upright features (doors, entrances…): their faces are often not detected as planes on Tier B, but the
        //    floor where they stand usually is. Sample the bottom edge of the box; same validation rules apply.
        guard SpatialFeatureType.isUpright(featureType) else { return .notPlaced(firstFailure) }
        let baseHits = geometry.baseSensorSamples(box: box).compactMap { raycast(geometry.worldRay(sensorPixel: $0)) }
        switch HitAggregation.aggregate(hits: baseHits, geometry: geometry, box: box, rules: rules) {
        case .success(let point): return .placed(transform: SpatialMath.translation(point), method: .autoRaycast)
        case .failure: return .notPlaced(firstFailure)
        }
    }
}
