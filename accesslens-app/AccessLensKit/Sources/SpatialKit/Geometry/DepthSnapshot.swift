import Foundation
import simd

/// A copy of `ARFrame.sceneDepth` (Tier A): depth in metres along the camera's −z axis and ARKit confidence
/// (0 low, 1 medium, 2 high), both in sensor orientation at the depth map's resolution (≈ 256 × 192).
public struct DepthSnapshot: Sendable, Hashable {
    public var size: PixelSize
    /// Row-major, `size.width * size.height` values.
    public var depth: [Float]
    /// Row-major, same layout as `depth`; `nil` when ARKit gave no confidence map (then every sample is accepted).
    public var confidence: [UInt8]?

    /// Minimum confidence used for placement: medium (09 §3.3 step 4).
    public static let minimumConfidence: UInt8 = 1

    public init(size: PixelSize, depth: [Float], confidence: [UInt8]?) {
        precondition(depth.count == size.width * size.height, "depth count must match size")
        precondition(confidence.map { $0.count == depth.count } ?? true, "confidence count must match depth")
        self.size = size
        self.depth = depth
        self.confidence = confidence
    }

    /// Nearest-neighbour depth at a sensor pixel, or `nil` when outside, non-finite, ≤ 0, or below `minimumConfidence`.
    public func depth(
        atSensorPixel p: ImagePoint,
        sensorSize: PixelSize,
        minimumConfidence: UInt8 = DepthSnapshot.minimumConfidence
    ) -> Float? {
        let x = Int((p.x * Double(size.width) / Double(sensorSize.width)).rounded(.down))
        let y = Int((p.y * Double(size.height) / Double(sensorSize.height)).rounded(.down))
        guard x >= 0, y >= 0, x < size.width, y < size.height else { return nil }
        let i = y * size.width + x
        if let confidence, confidence[i] < minimumConfidence { return nil }
        let z = depth[i]
        guard z.isFinite, z > 0 else { return nil }
        return z
    }
}

extension KeyframeGeometry {
    /// Depth hits for sensor-pixel samples (09 §3.3 step 4): one world point per accepted depth value.
    public func depthHits(samples: [ImagePoint], depth: DepthSnapshot) -> [SIMD3<Float>] {
        samples.compactMap { p in
            depth.depth(atSensorPixel: p, sensorSize: imageTransform.sensorSize).map { worldPoint(sensorPixel: p, depth: $0) }
        }
    }

    /// The 3×3 grid for a region hint, as sensor pixels.
    /// Base-fallback samples (bottom edge of the box) in sensor pixels.
    public func baseSensorSamples(box: NormalizedBox) -> [ImagePoint] {
        SamplingGrid.basePoints(in: box).map { imageTransform.sensorPixel(fromNormalizedUpright: $0) }
    }

    public func sensorSamples(box: NormalizedBox, featureType: String) -> [ImagePoint] {
        SamplingGrid.points(in: box, featureType: featureType).map { imageTransform.sensorPixel(fromNormalizedUpright: $0) }
    }
}
