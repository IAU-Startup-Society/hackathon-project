import CoreGraphics
import Foundation
import simd

/// Maps upright-normalised points of a **past** frame (where a mask was computed) to points of the **current** view.
///
/// Chain (column vectors): `view = V · D · P⁻¹ · H · P · A · p`
/// - `A`: upright-normalised → sensor-normalised (inverse of the capture rotation; `ImageTransform.normalizedSensor`)
/// - `P`: sensor-normalised → sensor pixels (`diag(W, H, 1)`)
/// - `H`: rotation-only homography from the mask frame's camera to the current camera, `K·F·R_nowᵀ·R_then·F·K⁻¹`
///   with `F = diag(1, −1, −1)` (ARKit camera looks down −z with y up; image y goes down). Exact for camera
///   rotation; translation (parallax) is not compensated — the next inference frame replaces the mask anyway.
/// - `D`: `ARFrame.displayTransform(for:viewportSize:)` (normalised sensor image → normalised view, aspect fill)
/// - `V`: `diag(viewWidth, viewHeight, 1)`
public struct OverlayProjection: Sendable, Equatable {
    public let matrix: simd_double3x3

    public init(matrix: simd_double3x3) {
        self.matrix = matrix
    }

    public static let identity = OverlayProjection(matrix: matrix_identity_double3x3)

    public init(
        orientation: FrameOrientation, sensorSize: PixelSize, intrinsics: CameraIntrinsics,
        maskCameraTransform: simd_float4x4, currentCameraTransform: simd_float4x4,
        displayTransform: CGAffineTransform, viewSize: CGSize, compensateRotation: Bool = true
    ) {
        let a = Self.uprightToSensorNormalized(orientation)
        let p = simd_double3x3(diagonal: SIMD3(Double(sensorSize.width), Double(sensorSize.height), 1))
        let h = compensateRotation
            ? Self.rotationHomography(intrinsics: intrinsics, from: maskCameraTransform, to: currentCameraTransform)
            : matrix_identity_double3x3
        let d = simd_double3x3(rows: [
            SIMD3(Double(displayTransform.a), Double(displayTransform.c), Double(displayTransform.tx)),
            SIMD3(Double(displayTransform.b), Double(displayTransform.d), Double(displayTransform.ty)),
            SIMD3(0, 0, 1),
        ])
        let v = simd_double3x3(diagonal: SIMD3(Double(viewSize.width), Double(viewSize.height), 1))
        matrix = v * d * p.inverse * h * p * a
    }

    /// Applies the projective map (with perspective divide).
    public func apply(_ p: UprightPoint) -> CGPoint {
        let r = matrix * SIMD3(p.x, p.y, 1)
        let w = abs(r.z) < 1e-9 ? 1e-9 : r.z
        return CGPoint(x: r.x / w, y: r.y / w)
    }

    /// Upright-normalised → sensor-normalised as a 3×3 affine (matches `ImageTransform.normalizedSensor`).
    public static func uprightToSensorNormalized(_ o: FrameOrientation) -> simd_double3x3 {
        switch o {
        case .up: return matrix_identity_double3x3
        case .right: return simd_double3x3(rows: [SIMD3(0, 1, 0), SIMD3(-1, 0, 1), SIMD3(0, 0, 1)])   // (y, 1−x)
        case .down: return simd_double3x3(rows: [SIMD3(-1, 0, 1), SIMD3(0, -1, 1), SIMD3(0, 0, 1)])  // (1−x, 1−y)
        case .left: return simd_double3x3(rows: [SIMD3(0, -1, 1), SIMD3(1, 0, 0), SIMD3(0, 0, 1)])   // (1−y, x)
        }
    }

    /// Sensor pixel (frame `from`) → sensor pixel (frame `to`) for pure camera rotation.
    public static func rotationHomography(intrinsics k: CameraIntrinsics, from: simd_float4x4, to: simd_float4x4) -> simd_double3x3 {
        let K = simd_double3x3(rows: [
            SIMD3(Double(k.fx), 0, Double(k.cx)), SIMD3(0, Double(k.fy), Double(k.cy)), SIMD3(0, 0, 1),
        ])
        let F = simd_double3x3(diagonal: SIMD3(1, -1, -1))
        let r = { (t: simd_float4x4) -> simd_double3x3 in
            simd_double3x3(columns: (
                SIMD3(Double(t.columns.0.x), Double(t.columns.0.y), Double(t.columns.0.z)),
                SIMD3(Double(t.columns.1.x), Double(t.columns.1.y), Double(t.columns.1.z)),
                SIMD3(Double(t.columns.2.x), Double(t.columns.2.y), Double(t.columns.2.z))
            ))
        }
        return K * F * r(to).transpose * r(from) * F * K.inverse
    }

    /// Upright → upright map between two frames of the same orientation (for tracker prediction).
    public static func uprightMotion(
        orientation: FrameOrientation, sensorSize: PixelSize, intrinsics: CameraIntrinsics,
        from: simd_float4x4, to: simd_float4x4
    ) -> (UprightPoint) -> UprightPoint {
        let a = uprightToSensorNormalized(orientation)
        let p = simd_double3x3(diagonal: SIMD3(Double(sensorSize.width), Double(sensorSize.height), 1))
        let h = rotationHomography(intrinsics: intrinsics, from: from, to: to)
        let m = a.inverse * p.inverse * h * p * a
        return { q in
            let r = m * SIMD3(q.x, q.y, 1)
            return UprightPoint(r.x / r.z, r.y / r.z)
        }
    }

    /// Angle (radians) between two camera orientations — used for scene-change gating.
    public static func rotationAngle(from: simd_float4x4, to: simd_float4x4) -> Double {
        let fa = SIMD3(from.columns.2.x, from.columns.2.y, from.columns.2.z)
        let fb = SIMD3(to.columns.2.x, to.columns.2.y, to.columns.2.z)
        return Double(acos(max(-1, min(1, simd_dot(simd_normalize(fa), simd_normalize(fb))))))
    }

    /// `CATransform3D` (row-vector convention) equal to this map applied to a layer whose bounds are the unit square
    /// scaled by `contentSize` (so a layer of `contentSize` points shows upright-normalised content).
    public func caTransformComponents(contentSize: CGSize) -> [CGFloat] {
        let s = simd_double3x3(diagonal: SIMD3(1 / Double(contentSize.width), 1 / Double(contentSize.height), 1))
        let m = matrix * s
        // [x y z 1]·T = [x' y' z' w']; x' = m00 x + m01 y + m02 …, w' = m20 x + m21 y + m22.
        let c = { (r: Int, col: Int) in CGFloat(m[col][r]) }
        return [
            c(0, 0), c(1, 0), 0, c(2, 0),
            c(0, 1), c(1, 1), 0, c(2, 1),
            0, 0, 1, 0,
            c(0, 2), c(1, 2), 0, c(2, 2),
        ]
    }
}
