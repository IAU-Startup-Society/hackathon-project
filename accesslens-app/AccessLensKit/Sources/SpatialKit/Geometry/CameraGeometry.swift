import Foundation
import simd

/// Pinhole intrinsics of the sensor image (`ARCamera.intrinsics`), in sensor pixels.
public struct CameraIntrinsics: Sendable, Hashable, Codable {
    public var fx: Float
    public var fy: Float
    public var cx: Float
    public var cy: Float

    public init(fx: Float, fy: Float, cx: Float, cy: Float) {
        self.fx = fx
        self.fy = fy
        self.cx = cx
        self.cy = cy
    }

    /// From ARKit's column-major `simd_float3x3` (`columns.2` holds `cx, cy, 1`).
    public init(_ m: simd_float3x3) {
        self.init(fx: m.columns.0.x, fy: m.columns.1.y, cx: m.columns.2.x, cy: m.columns.2.y)
    }

    public var matrix: simd_float3x3 {
        simd_float3x3(columns: (SIMD3(fx, 0, 0), SIMD3(0, fy, 0), SIMD3(cx, cy, 1)))
    }

    /// Row-major 3×3 for `FrameMeta.cameraIntrinsics`: `[fx, 0, cx, 0, fy, cy, 0, 0, 1]`.
    public var rowMajor: [Float] { [fx, 0, cx, 0, fy, cy, 0, 0, 1] }

    /// Scales the intrinsics to another image size of the same orientation (e.g. the depth map).
    public func scaled(from: PixelSize, to: PixelSize) -> CameraIntrinsics {
        let sx = Float(to.width) / Float(from.width), sy = Float(to.height) / Float(from.height)
        return CameraIntrinsics(fx: fx * sx, fy: fy * sy, cx: cx * sx, cy: cy * sy)
    }
}

/// A ray in ARKit world space (metres). `direction` is unit length.
public struct WorldRay: Sendable, Hashable {
    public var origin: SIMD3<Float>
    public var direction: SIMD3<Float>

    public init(origin: SIMD3<Float>, direction: SIMD3<Float>) {
        self.origin = origin
        self.direction = direction
    }

    public func point(at distance: Float) -> SIMD3<Float> { origin + direction * distance }
}

/// Everything about a keyframe's camera needed for the region → world maths, independent of ARKit.
public struct KeyframeGeometry: Sendable, Equatable {
    /// `ARCamera.transform` at capture (camera → world). ARKit camera space: +x right, +y up, −z forward,
    /// aligned with the sensor image (landscape).
    public var cameraTransform: simd_float4x4
    public var intrinsics: CameraIntrinsics
    public var imageTransform: ImageTransform

    public init(cameraTransform: simd_float4x4, intrinsics: CameraIntrinsics, imageTransform: ImageTransform) {
        self.cameraTransform = cameraTransform
        self.intrinsics = intrinsics
        self.imageTransform = imageTransform
    }

    /// Camera position in world space, `T_kf · (0,0,0,1)`.
    public var cameraOrigin: SIMD3<Float> {
        let c = cameraTransform.columns.3
        return SIMD3(c.x, c.y, c.z)
    }

    /// Camera-space direction through sensor pixel `(u, v)`: `((u − cx)/fx, −(v − cy)/fy, −1)` (not normalised;
    /// its z is −1 so that `d · z` is the camera point at depth `z`).
    public func cameraDirection(sensorPixel p: ImagePoint) -> SIMD3<Float> {
        SpatialMath.cameraDirection(sensorPixel: p, intrinsics: intrinsics)
    }

    /// World ray through sensor pixel `(u, v)` from the **keyframe** pose: `o = T·0`, `D = normalize(R·d)`.
    public func worldRay(sensorPixel p: ImagePoint) -> WorldRay {
        let d = cameraDirection(sensorPixel: p)
        let r = SpatialMath.rotation(of: cameraTransform)
        return WorldRay(origin: cameraOrigin, direction: simd_normalize(r * d))
    }

    /// World ray through a normalised point of the uploaded upright image.
    public func worldRay(normalizedUpright p: ImagePoint) -> WorldRay {
        worldRay(sensorPixel: imageTransform.sensorPixel(fromNormalizedUpright: p))
    }

    /// World point at depth `z` (metres along the camera's −z axis) behind sensor pixel `(u, v)`:
    /// `T · (d.x·z, d.y·z, −z, 1)`.
    public func worldPoint(sensorPixel p: ImagePoint, depth z: Float) -> SIMD3<Float> {
        let d = cameraDirection(sensorPixel: p)
        let w = cameraTransform * SIMD4(d.x * z, d.y * z, -z, 1)
        return SIMD3(w.x, w.y, w.z)
    }

    /// Projects a world point into the keyframe's sensor image. `nil` when the point is not in front of the camera.
    public func projectToSensor(worldPoint: SIMD3<Float>) -> ImagePoint? {
        SpatialMath.project(worldPoint: worldPoint, cameraTransform: cameraTransform, intrinsics: intrinsics)
    }

    /// Projects a world point into the uploaded upright image (normalised). `nil` when behind the camera.
    public func projectToNormalizedUpright(worldPoint: SIMD3<Float>) -> ImagePoint? {
        projectToSensor(worldPoint: worldPoint).map { imageTransform.normalizedUpright(fromSensorPixel: $0) }
    }
}

/// Free functions of the camera maths (09 §3.3 step 3).
public enum SpatialMath {
    public static func cameraDirection(sensorPixel p: ImagePoint, intrinsics k: CameraIntrinsics) -> SIMD3<Float> {
        SIMD3(
            (Float(p.x) - k.cx) / k.fx,
            -(Float(p.y) - k.cy) / k.fy,
            -1
        )
    }

    /// Upper-left 3×3 of a rigid transform.
    public static func rotation(of t: simd_float4x4) -> simd_float3x3 {
        simd_float3x3(
            columns: (
                SIMD3(t.columns.0.x, t.columns.0.y, t.columns.0.z),
                SIMD3(t.columns.1.x, t.columns.1.y, t.columns.1.z),
                SIMD3(t.columns.2.x, t.columns.2.y, t.columns.2.z)
            )
        )
    }

    /// World point → camera space using the inverse of `cameraTransform`.
    public static func cameraSpace(worldPoint: SIMD3<Float>, cameraTransform: simd_float4x4) -> SIMD3<Float> {
        let c = cameraTransform.inverse * SIMD4(worldPoint, 1)
        return SIMD3(c.x, c.y, c.z)
    }

    /// Pinhole projection into sensor pixels: `u = fx·x/(−z) + cx`, `v = cy − fy·y/(−z)`.
    /// `nil` when the camera-space point is not in front of the camera (z ≥ −1 mm).
    public static func project(
        worldPoint: SIMD3<Float>,
        cameraTransform: simd_float4x4,
        intrinsics k: CameraIntrinsics
    ) -> ImagePoint? {
        let p = cameraSpace(worldPoint: worldPoint, cameraTransform: cameraTransform)
        guard p.z < -0.001 else { return nil }
        let depth = -p.z
        return ImagePoint(
            Double(k.fx * p.x / depth + k.cx),
            Double(k.cy - k.fy * p.y / depth)
        )
    }

    /// Transform with identity rotation and the given translation.
    public static func translation(_ p: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(p, 1)
        return m
    }
}

extension simd_float4x4 {
    /// The 16 elements in column-major order (06 §4.5 `spatial_anchors.transform`, `POST /observations/{id}/anchors`).
    public var columnMajorArray: [Float] {
        [columns.0, columns.1, columns.2, columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }
    }

    /// Builds a matrix from 16 column-major elements; `nil` if the count is not 16.
    public init?(columnMajor a: [Float]) {
        guard a.count == 16 else { return nil }
        self.init(columns: (
            SIMD4(a[0], a[1], a[2], a[3]),
            SIMD4(a[4], a[5], a[6], a[7]),
            SIMD4(a[8], a[9], a[10], a[11]),
            SIMD4(a[12], a[13], a[14], a[15])
        ))
    }

    /// Translation part (`columns.3.xyz`).
    public var translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }
}
