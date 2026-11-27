import Foundation
import simd

/// Where an object is relative to the **observed candidate passage** (docs/path-first/05 §2.4). Replaces the Live 2.0
/// "camera heading ± width" band when a passage is available: an object beside the passage is not a hazard just
/// because it is near the camera's direction, and an object that ends the passage is relevant even off-centre.
public enum PassageRelation: String, Sendable, Hashable {
    /// Stands inside the passage (e.g. seen before the ground evidence caught up).
    case inPassage
    /// Stands where the passage stops (it is the reason the passage stops or narrows).
    case endsPassage
    /// Not in or at the end of the observed passage — quiet by default.
    case outside
}

public enum PassageRelevance {
    /// Metric: an object's floor contact points against the passage centre line.
    /// - Parameter halfNeed: half of the analysis width + margin (metres).
    public static func relation(groundPoints: [SIMD3<Float>], passage: CandidatePassage, halfNeed: Float) -> PassageRelation {
        guard !groundPoints.isEmpty, passage.points.count > 1 else { return .outside }
        let d = groundPoints.map { distance(xz($0), polyline: passage.points.map(xz)) }.min() ?? .infinity
        if d <= halfNeed + 0.15 { return .inPassage }
        let blocking: Set<PassageEnd> = [.obstacle, .person, .levelChange, .doorway, .narrowing]
        if blocking.contains(passage.end) {
            let e = xz(passage.endPoint)
            if groundPoints.contains(where: { simd_distance(xz($0), e) <= halfNeed + 0.5 }) { return .endsPassage }
        }
        return .outside
    }

    /// Image only: an object's footprint against the image-space passage band.
    public static func relation(footprint f: GroundFootprint, passage p: ImagePassage) -> PassageRelation {
        let x0 = min(f.left.x, f.right.x), x1 = max(f.left.x, f.right.x)
        let footY = max(f.left.y, f.right.y)
        // Near the top of the band and across it: this is what the band stops at.
        if abs(footY - p.topY) <= 0.06, let span = p.endSpan, x1 >= span.lowerBound, x0 <= span.upperBound { return .endsPassage }
        guard footY > p.topY, let (l, r) = bounds(at: footY, p) else { return .outside }
        return x1 >= l && x0 <= r ? .inPassage : .outside
    }

    /// Left/right bounds of the band at upright y (interpolated between recorded rows).
    static func bounds(at y: Double, _ p: ImagePassage) -> (Double, Double)? {
        guard p.left.count == p.right.count, !p.left.isEmpty else { return nil }
        for k in 1..<max(1, p.left.count) where k < p.left.count {
            let a = p.left[k - 1], b = p.left[k]
            if y <= a.y && y >= b.y {
                let t = a.y == b.y ? 0 : (a.y - y) / (a.y - b.y)
                return (a.x + (b.x - a.x) * t, p.right[k - 1].x + (p.right[k].x - p.right[k - 1].x) * t)
            }
        }
        if let first = p.left.first, y >= first.y { return (first.x, p.right[0].x) }
        return nil
    }

    @inline(__always) static func xz(_ p: SIMD3<Float>) -> SIMD2<Float> { SIMD2(p.x, p.z) }

    static func distance(_ p: SIMD2<Float>, polyline: [SIMD2<Float>]) -> Float {
        var best = Float.infinity
        for (a, b) in zip(polyline, polyline.dropFirst()) {
            let ab = b - a
            let t = simd_length_squared(ab) > 0 ? max(0, min(1, simd_dot(p - a, ab) / simd_length_squared(ab))) : 0
            best = min(best, simd_distance(p, a + ab * t))
        }
        return best
    }
}

/// A horizontal plane candidate for the floor (from ARKit plane anchors), independent of ARKit for testing.
public struct PlaneCandidate: Sendable, Equatable {
    public var y: Float
    /// Area of the plane's extent (m²).
    public var area: Float
    public var classifiedFloor: Bool
    public init(y: Float, area: Float, classifiedFloor: Bool) {
        self.y = y
        self.area = area
        self.classifiedFloor = classifiedFloor
    }
}

public enum FloorPlaneEstimator {
    /// Minimum height of the camera above a plane for it to be taken as the floor (not a desk or seat). Seated
    /// wheelchair users hold the phone lower than standing people, so this is deliberately modest.
    public static let minCameraHeight: Float = 0.45
    public static let minArea: Float = 0.25

    /// Prefers the largest plane classified as floor; else the largest large-enough horizontal plane well below the
    /// camera. nil when nothing qualifies (then only the image-space passage is shown).
    public static func select(_ planes: [PlaneCandidate], cameraY: Float) -> FloorPlane? {
        let below = planes.filter { cameraY - $0.y >= minCameraHeight && $0.area >= minArea }
        if let f = below.filter(\.classifiedFloor).max(by: { $0.area < $1.area }) {
            return FloorPlane(y: f.y, support: .classifiedFloorPlane)
        }
        // The lowest large plane (a table top is higher than the floor).
        if let lowest = below.min(by: { $0.y < $1.y }) {
            return FloorPlane(y: lowest.y, support: .horizontalPlane)
        }
        return nil
    }
}
