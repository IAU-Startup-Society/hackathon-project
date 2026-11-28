import CoreGraphics
import Domain
import Foundation
import simd

/// Where the 360° viewer looks: yaw/pitch of the view centre and the field of view, all in degrees.
///
/// `yawDeg` uses the tour convention (06 §6, 09 §6.2): 0 = horizontal centre of the equirectangular image, positive to
/// the right, wrapped to (−180, 180]. `pitchDeg` is positive up, clamped to ±`PanoramaGeometry.pitchLimitDeg` (looking
/// straight up or down makes yaw meaningless and the drag direction confusing). `fieldOfViewDeg` is the angle across
/// the **shorter** side of the viewport, so portrait and landscape feel the same; clamped to `fieldOfViewRange`.
public struct PanoramaCamera: Equatable, Sendable {
    public var yawDeg: Double
    public var pitchDeg: Double
    public var fieldOfViewDeg: Double

    public init(yawDeg: Double, pitchDeg: Double, fieldOfViewDeg: Double = PanoramaGeometry.defaultFieldOfViewDeg) {
        self.yawDeg = PanoramaGeometry.wrapYaw(yawDeg)
        self.pitchDeg = PanoramaGeometry.clampPitch(pitchDeg)
        self.fieldOfViewDeg = PanoramaGeometry.clampFieldOfView(fieldOfViewDeg)
    }

    /// The node's start view (`initialYawDeg` / `initialPitchDeg`).
    public static func initial(for node: TourNode, fieldOfViewDeg: Double = PanoramaGeometry.defaultFieldOfViewDeg) -> PanoramaCamera {
        PanoramaCamera(yawDeg: node.initialYawDeg, pitchDeg: node.initialPitchDeg, fieldOfViewDeg: fieldOfViewDeg)
    }
}

/// Pure maths of the 360° viewer. The renderer (`PanoramaView`: a RealityKit sphere built by `sphereMesh`) and the
/// SwiftUI marker overlay use the same formulas, so a hotspot sits on the pixel it was authored on.
///
/// Frame: x right, y up, −z forward (09 §6.2). A direction at (yaw y, pitch p) is `(cos p · sin y, sin p, −cos p · cos y)`;
/// a direction maps back with `yaw = atan2(x, −z)`, `pitch = asin(y)`. Equirectangular texture: `u = 0.5 + yaw / 360`,
/// `v = 0.5 − pitch / 180` from the top (06 §6: `u = (yaw + 180) / 360`). Every sphere vertex carries the texture
/// coordinate of its own direction, so screen-right is always yaw-increasing: no mirror image, unlike a naively
/// textured sphere seen from inside.
public enum PanoramaGeometry {
    public static let pitchLimitDeg = 85.0
    public static let fieldOfViewRange: ClosedRange<Double> = 40...100
    public static let defaultFieldOfViewDeg = 75.0
    /// One press of Look left / Look right.
    public static let yawStepDeg = 30.0
    /// One press of Look up / Look down.
    public static let pitchStepDeg = 15.0
    /// One Zoom in / Zoom out accessibility action.
    public static let zoomStepDeg = 15.0

    /// Largest texture width the viewer uploads. 4096 × 2048 RGBA = 32 MiB (+ ⅓ for mipmaps); 03 §6 defaults to this
    /// for the A15 (iPhone 13, 4 GB RAM, 16 384 px texture limit). 8192 would be 128 MiB per copy, too much next to the
    /// decoded image and the rest of the app, for a detail gain you only see when zoomed in. Larger images are
    /// downsampled on decode (`PanoramaTexture`).
    public static let maxTextureWidth = 4096

    // MARK: Clamping

    /// Wraps any yaw to (−180, 180].
    public static func wrapYaw(_ yaw: Double) -> Double {
        guard yaw.isFinite else { return 0 }
        var wrapped = yaw.truncatingRemainder(dividingBy: 360)
        if wrapped <= -180 { wrapped += 360 }
        if wrapped > 180 { wrapped -= 360 }
        return wrapped
    }

    public static func clampPitch(_ pitch: Double) -> Double {
        guard pitch.isFinite else { return 0 }
        return min(max(pitch, -pitchLimitDeg), pitchLimitDeg)
    }

    public static func clampFieldOfView(_ fov: Double) -> Double {
        guard fov.isFinite else { return defaultFieldOfViewDeg }
        return min(max(fov, fieldOfViewRange.lowerBound), fieldOfViewRange.upperBound)
    }

    // MARK: Directions

    public static func direction(yawDeg: Double, pitchDeg: Double) -> SIMD3<Double> {
        let y = yawDeg * .pi / 180, p = pitchDeg * .pi / 180
        return SIMD3(cos(p) * sin(y), sin(p), -cos(p) * cos(y))
    }

    /// Yaw/pitch (degrees) of a direction; the inverse of `direction(yawDeg:pitchDeg:)`.
    public static func angles(of direction: SIMD3<Double>) -> (yawDeg: Double, pitchDeg: Double) {
        let length = (direction * direction).sum().squareRoot()
        guard length > 0 else { return (0, 0) }
        let d = direction / length
        return (wrapYaw(atan2(d.x, -d.z) * 180 / .pi), asin(min(max(d.y, -1), 1)) * 180 / .pi)
    }

    /// Camera basis: forward (view centre), right and up, orthonormal. Up is tilted with pitch; right stays horizontal.
    public static func basis(_ camera: PanoramaCamera) -> (forward: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>) {
        let forward = direction(yawDeg: camera.yawDeg, pitchDeg: camera.pitchDeg)
        let y = camera.yawDeg * .pi / 180
        let right = SIMD3(cos(y), 0, sin(y))
        let up = SIMD3(
            right.y * forward.z - right.z * forward.y,
            right.z * forward.x - right.x * forward.z,
            right.x * forward.y - right.y * forward.x
        )
        return (forward, right, up)
    }

    /// Focal length in the viewport's units (points or pixels): the field of view spans the shorter side.
    public static func focalLength(viewport: CGSize, fieldOfViewDeg: Double) -> Double {
        let short = Double(min(viewport.width, viewport.height))
        let half = clampFieldOfView(fieldOfViewDeg) * .pi / 360
        return short / 2 / tan(half)
    }

    // MARK: Projection

    /// Screen position (top-left origin, y down) of the direction (yaw, pitch), or nil when it is behind the camera.
    /// The point may lie outside the viewport; use `visiblePoint` to hide off-screen markers.
    public static func project(yawDeg: Double, pitchDeg: Double, camera: PanoramaCamera, viewport: CGSize) -> CGPoint? {
        guard viewport.width > 0, viewport.height > 0 else { return nil }
        let d = direction(yawDeg: yawDeg, pitchDeg: pitchDeg)
        let (forward, right, up) = basis(camera)
        let z = (d * forward).sum()
        // Behind or at the camera plane (perspective is undefined there). 1e-6 ≈ 90° off-axis.
        guard z > 1e-6 else { return nil }
        let f = focalLength(viewport: viewport, fieldOfViewDeg: camera.fieldOfViewDeg)
        let x = (d * right).sum() / z, y = (d * up).sum() / z
        return CGPoint(x: Double(viewport.width) / 2 + f * x, y: Double(viewport.height) / 2 - f * y)
    }

    /// Like `project`, but nil also when the point is outside the viewport grown by `margin` on every side.
    public static func visiblePoint(yawDeg: Double, pitchDeg: Double, camera: PanoramaCamera, viewport: CGSize, margin: CGFloat = 0) -> CGPoint? {
        guard let point = project(yawDeg: yawDeg, pitchDeg: pitchDeg, camera: camera, viewport: viewport) else { return nil }
        let bounds = CGRect(origin: .zero, size: viewport).insetBy(dx: -margin, dy: -margin)
        return bounds.contains(point) ? point : nil
    }

    /// Screen position of a spherical anchor; nil for image anchors, behind the camera or off screen.
    public static func visiblePoint(of anchor: TourAnchor, camera: PanoramaCamera, viewport: CGSize, margin: CGFloat = 0) -> CGPoint? {
        guard case .spherical(let yaw, let pitch) = anchor else { return nil }
        return visiblePoint(yawDeg: yaw, pitchDeg: pitch, camera: camera, viewport: viewport, margin: margin)
    }

    /// The direction under a screen point (inverse projection) — used for the authoring tap read-out.
    public static func angles(at point: CGPoint, camera: PanoramaCamera, viewport: CGSize) -> (yawDeg: Double, pitchDeg: Double) {
        let f = focalLength(viewport: viewport, fieldOfViewDeg: camera.fieldOfViewDeg)
        let x = (Double(point.x) - Double(viewport.width) / 2) / f
        let y = -(Double(point.y) - Double(viewport.height) / 2) / f
        let (forward, right, up) = basis(camera)
        return angles(of: forward + x * right + y * up)
    }

    // MARK: Gestures and controls

    /// Drag-to-look: content follows the finger, so dragging right looks left and dragging down looks up.
    /// One point of drag turns by the angle one point subtends at the view centre.
    public static func panned(_ start: PanoramaCamera, translation: CGSize, viewport: CGSize) -> PanoramaCamera {
        guard viewport.width > 0, viewport.height > 0 else { return start }
        let degreesPerPoint = 180 / .pi / focalLength(viewport: viewport, fieldOfViewDeg: start.fieldOfViewDeg)
        return PanoramaCamera(
            yawDeg: start.yawDeg - Double(translation.width) * degreesPerPoint,
            pitchDeg: start.pitchDeg + Double(translation.height) * degreesPerPoint,
            fieldOfViewDeg: start.fieldOfViewDeg
        )
    }

    /// Pinch: spreading the fingers (scale > 1) narrows the field of view (zooms in).
    public static func zoomed(_ start: PanoramaCamera, magnification: Double) -> PanoramaCamera {
        guard magnification > 0, magnification.isFinite else { return start }
        return PanoramaCamera(yawDeg: start.yawDeg, pitchDeg: start.pitchDeg, fieldOfViewDeg: start.fieldOfViewDeg / magnification)
    }

    public static func turned(_ camera: PanoramaCamera, yawBy: Double = 0, pitchBy: Double = 0, fieldOfViewBy: Double = 0) -> PanoramaCamera {
        PanoramaCamera(yawDeg: camera.yawDeg + yawBy, pitchDeg: camera.pitchDeg + pitchBy, fieldOfViewDeg: camera.fieldOfViewDeg + fieldOfViewBy)
    }

    /// Yaw relative to the node's start view, (−180, 180]: positive = right of it.
    public static func relativeYaw(_ camera: PanoramaCamera, initialYawDeg: Double) -> Double {
        wrapYaw(camera.yawDeg - initialYawDeg)
    }

    // MARK: Moving between nodes

    /// Yaw to open `target` with after following `link` from `source`, where the viewer was looking at `currentYawDeg`.
    ///
    /// Rule (09 §6.2 "Transitions"): when both nodes are panoramas with a known `northOffsetDeg` (the yaw of true north
    /// in each image), the compass heading is kept: heading = yaw − northOffset in the source, so the target yaw is
    /// heading + its northOffset. The heading carried over is the link's own direction when the link is a spherical
    /// anchor (the direction of travel), otherwise the current view. Without both offsets the two images share no
    /// reference direction, so the target opens at its `initialYawDeg`.
    public static func arrivalYaw(currentYawDeg: Double, link: TourLink, from source: TourNode, to target: TourNode) -> Double {
        guard source.projection == .equirectangular, target.projection == .equirectangular,
              let sourceNorth = source.northOffsetDeg, let targetNorth = target.northOffsetDeg
        else { return wrapYaw(target.initialYawDeg) }
        let travelYaw: Double = if case .spherical(let yaw, _) = link.anchor { yaw } else { currentYawDeg }
        return wrapYaw(travelYaw - sourceNorth + targetNorth)
    }

    /// The camera to open `target` with: `arrivalYaw`, the target's start pitch and the current zoom.
    public static func arrivalCamera(current: PanoramaCamera, link: TourLink, from source: TourNode, to target: TourNode) -> PanoramaCamera {
        PanoramaCamera(
            yawDeg: arrivalYaw(currentYawDeg: current.yawDeg, link: link, from: source, to: target),
            pitchDeg: target.initialPitchDeg,
            fieldOfViewDeg: current.fieldOfViewDeg
        )
    }

    // MARK: Texture

    /// Pixel size to upload for an image of `width × height`: unchanged when it fits, otherwise scaled down (aspect
    /// kept, rounded) so the width is `maxWidth`. `maxWidth` is also capped by the GPU limit when given.
    public static func textureSize(width: Int, height: Int, maxWidth: Int = maxTextureWidth, deviceLimit: Int? = nil) -> (width: Int, height: Int) {
        guard width > 0, height > 0 else { return (0, 0) }
        let limit = max(1, min(maxWidth, deviceLimit ?? maxWidth))
        let largest = max(width, height)
        guard largest > limit else { return (width, height) }
        let scale = Double(limit) / Double(largest)
        return (max(1, Int((Double(width) * scale).rounded())), max(1, Int((Double(height) * scale).rounded())))
    }

    // MARK: Renderer

    /// Camera orientation for RealityKit (−z forward, y up): yaw right = rotation about +y by −yaw, then pitch up about
    /// the camera's own x axis. `orientation · (0, 0, −1) == direction(yaw, pitch)`.
    public static func orientation(_ camera: PanoramaCamera) -> simd_quatf {
        let yaw = simd_quatf(angle: Float(-camera.yawDeg * .pi / 180), axis: SIMD3<Float>(0, 1, 0))
        let pitch = simd_quatf(angle: Float(camera.pitchDeg * .pi / 180), axis: SIMD3<Float>(1, 0, 0))
        return yaw * pitch
    }

    public struct SphereMesh: Sendable {
        public var positions: [SIMD3<Float>]
        public var textureCoordinates: [SIMD2<Float>]
        public var indices: [UInt32]
    }

    /// Texture coordinate of a direction. RealityKit samples with t = 0 at the bottom row of the image (USD
    /// convention), so `t = 0.5 + pitch / 180`; `s = 0.5 + yaw / 360` (06 §6).
    public static func textureCoordinate(yawDeg: Double, pitchDeg: Double) -> SIMD2<Float> {
        SIMD2(Float(0.5 + yawDeg / 360), Float(0.5 + pitchDeg / 180))
    }

    /// The panorama sphere: a (yawSegments + 1) × (pitchSegments + 1) grid of vertices at `direction(yaw, pitch) · radius`,
    /// yaw −180…180 left to right, pitch 90…−90 top to bottom, each with the texture coordinate of its own direction
    /// (the column at yaw ±180 is duplicated so s runs 0…1 without wrapping inside a triangle).
    public static func sphereMesh(yawSegments: Int = 128, pitchSegments: Int = 64, radius: Float = 10) -> SphereMesh {
        let columns = max(yawSegments, 3), rows = max(pitchSegments, 2)
        var positions: [SIMD3<Float>] = [], coordinates: [SIMD2<Float>] = [], indices: [UInt32] = []
        positions.reserveCapacity((columns + 1) * (rows + 1))
        coordinates.reserveCapacity((columns + 1) * (rows + 1))
        for row in 0...rows {
            let pitch = 90 - 180 * Double(row) / Double(rows)
            for column in 0...columns {
                let yaw = -180 + 360 * Double(column) / Double(columns)
                let d = direction(yawDeg: yaw, pitchDeg: pitch)
                positions.append(SIMD3(Float(d.x), Float(d.y), Float(d.z)) * radius)
                coordinates.append(textureCoordinate(yawDeg: yaw, pitchDeg: pitch))
            }
        }
        let stride = UInt32(columns + 1)
        indices.reserveCapacity(columns * rows * 6)
        for row in 0..<UInt32(rows) {
            for column in 0..<UInt32(columns) {
                let a = row * stride + column, b = a + 1, c = a + stride, d = c + 1
                // Counter-clockwise seen from the centre (the material draws both faces anyway).
                indices += [a, c, b, b, c, d]
            }
        }
        return SphereMesh(positions: positions, textureCoordinates: coordinates, indices: indices)
    }
}

/// Device-motion look-around (optional, off by default). Pure: pitch comes from gravity, yaw from the gyro's rotation
/// rate about the world vertical — both in the device frame, so no reference-frame convention is involved.
public enum PanoramaMotion {
    /// - Parameters:
    ///   - gravity: `CMDeviceMotion.gravity` (device frame, in g).
    ///   - rotationRate: `CMDeviceMotion.rotationRate` (device frame, rad/s, bias-corrected).
    ///   - interval: seconds since the previous sample.
    /// The back camera looks along the device's −z axis. Pitch = asin(gravity.z): upright → 0, camera pointing at the
    /// ceiling → +90. Turning right (clockwise seen from above) is a negative rotation about world up (= −gravity), so
    /// yaw grows by −ω_up.
    public static func step(_ camera: PanoramaCamera, gravity: SIMD3<Double>, rotationRate: SIMD3<Double>, interval: Double) -> PanoramaCamera {
        let g = (gravity * gravity).sum().squareRoot()
        guard g > 0.1, interval > 0, interval < 0.5 else { return camera }
        let down = gravity / g
        let pitch = asin(min(max(down.z, -1), 1)) * 180 / .pi
        let rateAboutUp = (rotationRate * -down).sum()
        let yaw = camera.yawDeg - rateAboutUp * interval * 180 / .pi
        return PanoramaCamera(yawDeg: yaw, pitchDeg: pitch, fieldOfViewDeg: camera.fieldOfViewDeg)
    }
}
