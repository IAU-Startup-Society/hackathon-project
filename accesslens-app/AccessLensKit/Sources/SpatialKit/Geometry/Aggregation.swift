import Foundation
import simd

/// Acceptance thresholds for automatic placement (09 §3.3 step 6).
public struct AggregationRules: Sendable, Hashable {
    /// Minimum number of samples (out of 9) that must hit geometry.
    public var minimumHits: Int
    /// Maximum distance (m) of any accepted hit from the median point.
    public var maximumSpread: Float
    /// Allowed distance (m) between the keyframe camera and the median point.
    public var distanceRange: ClosedRange<Float>
    /// Tolerance (normalised upright units) for "the re-projected point falls inside the box"; absorbs float noise
    /// and the per-axis median not being one of the samples.
    public var reprojectionMargin: Double

    public init(
        minimumHits: Int = 3,
        maximumSpread: Float = 1.0,
        distanceRange: ClosedRange<Float> = 0.3...8.0,
        reprojectionMargin: Double = 0.02
    ) {
        self.minimumHits = minimumHits
        self.maximumSpread = maximumSpread
        self.distanceRange = distanceRange
        self.reprojectionMargin = reprojectionMargin
    }

    public static let standard = AggregationRules()
}

public enum HitAggregation {
    /// Component-wise median of 3D points (the mean of the two middle values for an even count).
    public static func median(_ points: [SIMD3<Float>]) -> SIMD3<Float>? {
        guard !points.isEmpty else { return nil }
        func med(_ values: [Float]) -> Float {
            let s = values.sorted()
            let n = s.count
            return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
        }
        return SIMD3(med(points.map(\.x)), med(points.map(\.y)), med(points.map(\.z)))
    }

    /// Largest distance of any point from `center`.
    public static func spread(_ points: [SIMD3<Float>], around center: SIMD3<Float>) -> Float {
        points.map { simd_distance($0, center) }.max() ?? 0
    }

    /// Median of the hits, validated against the rules and the keyframe's camera and region.
    /// The order of checks is fixed so the reported reason is deterministic: hits, spread, distance, reprojection.
    public static func aggregate(
        hits: [SIMD3<Float>],
        geometry: KeyframeGeometry,
        box: NormalizedBox,
        rules: AggregationRules = .standard
    ) -> Result<SIMD3<Float>, NotPlacedReason> {
        guard hits.count >= rules.minimumHits, let center = median(hits) else { return .failure(.tooFewHits) }
        guard spread(hits, around: center) <= rules.maximumSpread else { return .failure(.spreadTooLarge) }
        guard rules.distanceRange.contains(simd_distance(center, geometry.cameraOrigin)) else {
            return .failure(.distanceOutOfRange)
        }
        guard let projected = geometry.projectToNormalizedUpright(worldPoint: center),
              box.contains(projected, margin: rules.reprojectionMargin) else {
            return .failure(.reprojectionOutsideBox)
        }
        return .success(center)
    }
}
