import CoreGraphics
import Foundation
import simd

/// Projects world points on the floor into the current view (docs/path-first/04 §6): world → camera (current pose) →
/// sensor pixels (intrinsics) → normalised sensor → `displayTransform` → view points. The passage stays where it was
/// observed on the floor while the phone moves (world-anchored), unlike image-space masks.
public struct GroundOverlayProjection: Sendable {
    public let cameraTransform: simd_float4x4
    public let intrinsics: CameraIntrinsics
    public let sensorSize: PixelSize
    public let displayTransform: CGAffineTransform
    public let viewSize: CGSize
    /// Segments are clipped at this camera depth (metres) so points under or behind the phone never project.
    public var nearPlane: Float = 0.25

    private let inverse: simd_float4x4

    public init(cameraTransform: simd_float4x4, intrinsics: CameraIntrinsics, sensorSize: PixelSize, displayTransform: CGAffineTransform, viewSize: CGSize) {
        self.cameraTransform = cameraTransform
        self.intrinsics = intrinsics
        self.sensorSize = sensorSize
        self.displayTransform = displayTransform
        self.viewSize = viewSize
        inverse = cameraTransform.inverse
    }

    func cameraSpace(_ w: SIMD3<Float>) -> SIMD3<Float> {
        let c = inverse * SIMD4(w, 1)
        return SIMD3(c.x, c.y, c.z)
    }

    func view(cameraPoint p: SIMD3<Float>) -> CGPoint {
        let depth = -p.z
        let u = Double(intrinsics.fx * p.x / depth + intrinsics.cx) / Double(sensorSize.width)
        let v = Double(intrinsics.cy - intrinsics.fy * p.y / depth) / Double(sensorSize.height)
        let n = CGPoint(x: u, y: v).applying(displayTransform)
        return CGPoint(x: n.x * viewSize.width, y: n.y * viewSize.height)
    }

    /// One world point, or nil when it is closer than the near plane / behind the camera.
    public func project(_ w: SIMD3<Float>) -> CGPoint? {
        let p = cameraSpace(w)
        guard -p.z >= nearPlane else { return nil }
        return view(cameraPoint: p)
    }

    /// A polyline clipped at the near plane: returns the visible pieces in view coordinates.
    public func projectPolyline(_ pts: [SIMD3<Float>]) -> [[CGPoint]] {
        var pieces: [[CGPoint]] = []
        var current: [CGPoint] = []
        let cam = pts.map(cameraSpace)
        for k in cam.indices {
            let p = cam[k]
            let inFront = -p.z >= nearPlane
            if k > 0 {
                let q = cam[k - 1]
                let prevInFront = -q.z >= nearPlane
                if inFront != prevInFront {
                    // Crossing point on the near plane.
                    let t = (-nearPlane - q.z) / (p.z - q.z)
                    let x = q + (p - q) * t
                    current.append(view(cameraPoint: x))
                    if !inFront { pieces.append(current); current = [] }
                }
            }
            if inFront { current.append(view(cameraPoint: p)) }
        }
        if current.count > 1 { pieces.append(current) }
        return pieces.filter { $0.count > 1 }
    }
}

extension CandidatePassage {
    /// Left and right edges of the passage ribbon on the floor (world), from the centre line and half-widths.
    public func edges() -> (left: [SIMD3<Float>], right: [SIMD3<Float>]) {
        guard points.count > 1 else { return ([], []) }
        var l: [SIMD3<Float>] = [], r: [SIMD3<Float>] = []
        for k in points.indices {
            let a = points[max(0, k - 1)], b = points[min(points.count - 1, k + 1)]
            var d = SIMD3<Float>(b.x - a.x, 0, b.z - a.z)
            let len = simd_length(d)
            d = len > 1e-4 ? d / len : SIMD3(0, 0, -1)
            // Right of the walking direction on the floor (y up).
            let right = SIMD3<Float>(-d.z, 0, d.x)
            let h = halfWidths[k]
            l.append(points[k] - right * h)
            r.append(points[k] + right * h)
        }
        return (l, r)
    }
}
