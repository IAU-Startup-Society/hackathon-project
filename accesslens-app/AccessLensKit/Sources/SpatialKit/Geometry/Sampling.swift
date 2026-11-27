import Foundation

/// A region hint `[x0, y0, x1, y1]` in 0…1 of the uploaded upright image, origin top-left (06 §6).
public struct NormalizedBox: Sendable, Hashable, Codable {
    public var x0: Double
    public var y0: Double
    public var x1: Double
    public var y1: Double

    public init(x0: Double, y0: Double, x1: Double, y1: Double) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    /// From the API's `regionHint.bbox`. `nil` unless there are 4 finite values in 0…1 with `x0 < x1`, `y0 < y1`.
    public init?(bbox: [Double]) {
        guard bbox.count == 4, bbox.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
              bbox[0] < bbox[2], bbox[1] < bbox[3] else { return nil }
        self.init(x0: bbox[0], y0: bbox[1], x1: bbox[2], y1: bbox[3])
    }

    public var bbox: [Double] { [x0, y0, x1, y1] }
    public var width: Double { x1 - x0 }
    public var height: Double { y1 - y0 }
    public var center: ImagePoint { ImagePoint((x0 + x1) / 2, (y0 + y1) / 2) }

    /// Point at fractions `(fx, fy)` of the box (0 = left/top edge, 1 = right/bottom edge).
    public func point(fx: Double, fy: Double) -> ImagePoint {
        ImagePoint(x0 + fx * width, y0 + fy * height)
    }

    /// Whether `p` lies inside the box grown by `margin` (normalised units) on every side.
    public func contains(_ p: ImagePoint, margin: Double = 0) -> Bool {
        p.x >= x0 - margin && p.x <= x1 + margin && p.y >= y0 - margin && p.y <= y1 + margin
    }
}

/// The sample grid for region → anchor (09 §3.3 step 2).
public enum SamplingGrid {
    /// Column/row fractions of a 3×3 grid spanning the central 60 % of the box (20 % inset on each side).
    public static let centralFractions: [Double] = [0.2, 0.5, 0.8]
    /// Row fractions for floor-level features: the grid's 60 % span is shifted into the lower half (50…90 %
    /// of the box height), where the floor contact of steps, curbs and ramps usually is.
    public static let floorRowFractions: [Double] = [0.5, 0.7, 0.9]

    /// Nine normalised upright points, row by row (top to bottom, left to right).
    public static func points(in box: NormalizedBox, floorBiased: Bool) -> [ImagePoint] {
        let rows = floorBiased ? floorRowFractions : centralFractions
        return rows.flatMap { fy in centralFractions.map { fx in box.point(fx: fx, fy: fy) } }
    }

    /// Rows for the base fallback of upright features: just above the bottom edge of the box, where the feature
    /// meets the floor. Columns stay central so the points remain inside the box.
    public static let baseRowFractions: [Double] = [0.92, 0.96, 0.99]

    /// Nine points along the bottom of the box (the floor contact of an upright feature).
    public static func basePoints(in box: NormalizedBox) -> [ImagePoint] {
        baseRowFractions.flatMap { fy in centralFractions.map { fx in box.point(fx: fx, fy: fy) } }
    }

    public static func points(in box: NormalizedBox, featureType: String) -> [ImagePoint] {
        points(in: box, floorBiased: SpatialFeatureType.isFloorLevel(featureType))
    }
}
