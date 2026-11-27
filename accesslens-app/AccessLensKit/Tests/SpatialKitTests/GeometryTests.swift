import Foundation
import simd
import Testing
@testable import SpatialKit

// Realistic ARKit values for a 1920 × 1440 sensor image (07 §4.6 example).
let sensor = PixelSize(width: 1920, height: 1440)
let intrinsics = CameraIntrinsics(fx: 1430.1, fy: 1430.1, cx: 961.4, cy: 723.9)

func near(_ a: Double, _ b: Double, _ tol: Double = 1e-6) -> Bool { abs(a - b) <= tol }
func near(_ a: ImagePoint, _ b: ImagePoint, _ tol: Double = 1e-6) -> Bool { near(a.x, b.x, tol) && near(a.y, b.y, tol) }
func near(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ tol: Float = 1e-4) -> Bool { simd_distance(a, b) <= tol }

/// Camera pose of an iPhone held upright in portrait, looking along world −z, at `position`.
/// Sensor +x (image right) points to world down and sensor +y (image top) to world right, which is exactly what the
/// `.right` (rotate 90° clockwise) upload undoes.
func portraitPose(at position: SIMD3<Float> = .zero) -> simd_float4x4 {
    simd_float4x4(columns: (
        SIMD4(0, -1, 0, 0),
        SIMD4(1, 0, 0, 0),
        SIMD4(0, 0, 1, 0),
        SIMD4(position, 1)
    ))
}

@Suite("Image transform (upright ↔ sensor)")
struct ImageTransformTests {
    @Test("Portrait `.right`: (xu, yu) → (yu·Ws, (1 − xu)·Hs) — the formula in 09 §3.3")
    func portraitFormula() {
        let t = ImageTransform.forUpload(sensorSize: sensor, orientation: .right)
        for (xu, yu) in [(0.0, 0.0), (0.25, 0.75), (0.5, 0.5), (1.0, 0.1), (0.9, 1.0)] {
            let s = t.sensorPixel(fromNormalizedUpright: ImagePoint(xu, yu))
            #expect(near(s, ImagePoint(yu * 1920, (1 - xu) * 1440)))
        }
    }

    @Test("Corners land where a real rotation puts them", arguments: FrameOrientation.allCases)
    func corners(orientation: FrameOrientation) {
        let t = ImageTransform.forUpload(sensorSize: sensor, orientation: orientation)
        // Where the sensor image's top-left corner ends up in the upright image.
        let expected: ImagePoint = switch orientation {
        case .up: ImagePoint(0, 0)
        case .right: ImagePoint(1, 0)   // 90° CW: top-left → top-right
        case .down: ImagePoint(1, 1)    // 180°: top-left → bottom-right
        case .left: ImagePoint(0, 1)    // 90° CCW: top-left → bottom-left
        }
        #expect(near(t.normalizedUpright(fromSensorPixel: ImagePoint(0, 0)), expected))
        // And the sensor's top-right corner.
        let expectedTR: ImagePoint = switch orientation {
        case .up: ImagePoint(1, 0)
        case .right: ImagePoint(1, 1)
        case .down: ImagePoint(0, 1)
        case .left: ImagePoint(0, 0)
        }
        #expect(near(t.normalizedUpright(fromSensorPixel: ImagePoint(1920, 0)), expectedTR))
    }

    @Test("Sensor → upright → sensor round-trips in all orientations", arguments: FrameOrientation.allCases)
    func roundTrip(orientation: FrameOrientation) {
        let t = ImageTransform.forUpload(sensorSize: sensor, orientation: orientation)
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let s = ImagePoint(Double.random(in: 0...1920, using: &rng), Double.random(in: 0...1440, using: &rng))
            #expect(near(t.sensorPixel(fromNormalizedUpright: t.normalizedUpright(fromSensorPixel: s)), s, 1e-6))
            #expect(near(t.sensorPixel(fromUploadPixel: t.uploadPixel(fromSensorPixel: s)), s, 1e-6))
            let n = ImagePoint(Double.random(in: 0...1, using: &rng), Double.random(in: 0...1, using: &rng))
            #expect(near(t.normalizedUpright(fromSensorPixel: t.sensorPixel(fromNormalizedUpright: n)), n, 1e-9))
        }
    }

    @Test("Scaled uploads: 1920×1440 sensor → 1152×1536 portrait / 1536×1152 landscape, no upscaling")
    func uploadSizes() {
        let portrait = ImageTransform.forUpload(sensorSize: sensor, orientation: .right)
        #expect(portrait.uploadSize == PixelSize(width: 1152, height: 1536))
        #expect(near(portrait.scale, 0.8))
        #expect(ImageTransform.forUpload(sensorSize: sensor, orientation: .left).uploadSize == PixelSize(width: 1152, height: 1536))
        #expect(ImageTransform.forUpload(sensorSize: sensor, orientation: .up).uploadSize == PixelSize(width: 1536, height: 1152))
        #expect(ImageTransform.forUpload(sensorSize: sensor, orientation: .down).uploadSize == PixelSize(width: 1536, height: 1152))
        let small = ImageTransform.forUpload(sensorSize: PixelSize(width: 1280, height: 720), orientation: .right)
        #expect(small.uploadSize == PixelSize(width: 720, height: 1280))
        #expect(small.scale == 1)
        let odd = ImageTransform.forUpload(sensorSize: PixelSize(width: 1920, height: 1080), orientation: .right)
        #expect(odd.uploadSize == PixelSize(width: 864, height: 1536))
    }

    @Test("Upload pixels include the scale: portrait upload pixel (x, y) ↔ sensor (y/0.8, 1440 − x/0.8)")
    func uploadPixelScale() {
        let t = ImageTransform.forUpload(sensorSize: sensor, orientation: .right)
        #expect(near(t.sensorPixel(fromUploadPixel: ImagePoint(288, 384)), ImagePoint(480, 1080)))
        #expect(near(t.uploadPixel(fromSensorPixel: ImagePoint(480, 1080)), ImagePoint(288, 384)))
    }
}

@Suite("Keyframe rays and projection")
struct RayTests {
    let identityGeometry = KeyframeGeometry(
        cameraTransform: matrix_identity_float4x4,
        intrinsics: intrinsics,
        imageTransform: .forUpload(sensorSize: sensor, orientation: .up)
    )

    @Test("Intrinsics: ARKit column-major matrix ↔ row-major FrameMeta array")
    func intrinsicsLayout() {
        let m = simd_float3x3(columns: (SIMD3(1430.1, 0, 0), SIMD3(0, 1430.1, 0), SIMD3(961.4, 723.9, 1)))
        let k = CameraIntrinsics(m)
        #expect(k == intrinsics)
        #expect(k.rowMajor == [1430.1, 0, 961.4, 0, 1430.1, 723.9, 0, 0, 1])
        #expect(k.matrix == m)
    }

    @Test("Camera direction d = ((u − cx)/fx, −(v − cy)/fy, −1)")
    func cameraDirection() {
        #expect(near(identityGeometry.cameraDirection(sensorPixel: ImagePoint(961.4, 723.9)), SIMD3(0, 0, -1)))
        let d = identityGeometry.cameraDirection(sensorPixel: ImagePoint(961.4 + 1430.1, 723.9 + 715.05))
        #expect(near(d, SIMD3(1, -0.5, -1)))
    }

    @Test("World ray uses the keyframe transform (translation + rotation)")
    func worldRay() {
        // Camera at (1, 2, 3), yawed +90° about world y: camera −z (forward) points to world −x.
        let yaw = simd_float4x4(simd_quatf(angle: .pi / 2, axis: SIMD3(0, 1, 0)))
        var pose = yaw
        pose.columns.3 = SIMD4(1, 2, 3, 1)
        let g = KeyframeGeometry(cameraTransform: pose, intrinsics: intrinsics, imageTransform: identityGeometry.imageTransform)
        let ray = g.worldRay(sensorPixel: ImagePoint(961.4, 723.9))
        #expect(near(ray.origin, SIMD3(1, 2, 3)))
        #expect(near(ray.direction, SIMD3(-1, 0, 0)))
        // A pixel above the principal point looks up.
        #expect(g.worldRay(sensorPixel: ImagePoint(961.4, 0)).direction.y > 0.3)
        #expect(abs(simd_length(g.worldRay(sensorPixel: ImagePoint(0, 0)).direction) - 1) < 1e-5)
    }

    @Test("Depth point → projection returns the same pixel", arguments: FrameOrientation.allCases)
    func depthProjectionRoundTrip(orientation: FrameOrientation) {
        let g = KeyframeGeometry(
            cameraTransform: portraitPose(at: SIMD3(0.4, 1.4, -0.2)),
            intrinsics: intrinsics,
            imageTransform: .forUpload(sensorSize: sensor, orientation: orientation)
        )
        for p in [ImagePoint(100, 200), ImagePoint(961.4, 723.9), ImagePoint(1800, 1300)] {
            let w = g.worldPoint(sensorPixel: p, depth: 2.5)
            #expect(near(g.projectToSensor(worldPoint: w)!, p, 1e-2))
            // The point lies on the ray at distance |d|·z.
            let ray = g.worldRay(sensorPixel: p)
            #expect(near(ray.point(at: simd_distance(w, ray.origin)), w, 1e-3))
        }
    }

    @Test("Points behind the camera do not project")
    func behind() {
        #expect(identityGeometry.projectToSensor(worldPoint: SIMD3(0, 0, 1)) == nil)
        #expect(identityGeometry.projectToSensor(worldPoint: SIMD3(0, 0, -1)) != nil)
    }

    @Test("Portrait chain: world right/up shows up right/up in the upright image")
    func portraitChain() {
        let g = KeyframeGeometry(
            cameraTransform: portraitPose(),
            intrinsics: intrinsics,
            imageTransform: .forUpload(sensorSize: sensor, orientation: .right)
        )
        let rightUp = g.projectToNormalizedUpright(worldPoint: SIMD3(0.5, 0.5, -2))!
        #expect(rightUp.x > 0.5 && rightUp.y < 0.5)
        let leftDown = g.projectToNormalizedUpright(worldPoint: SIMD3(-0.5, -0.5, -2))!
        #expect(leftDown.x < 0.5 && leftDown.y > 0.5)
        // Region point → ray → hits the same world point.
        let ray = g.worldRay(normalizedUpright: rightUp)
        let t = -2 / ray.direction.z
        #expect(near(ray.point(at: t * 1) , SIMD3(0.5, 0.5, -2), 1e-3))
    }

    @Test("Transforms export as 16 column-major floats")
    func columnMajor() {
        let m = SpatialMath.translation(SIMD3(1, 2, 3))
        #expect(m.columnMajorArray == [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1, 2, 3, 1])
        let p = portraitPose(at: SIMD3(4, 5, 6))
        #expect(simd_float4x4(columnMajor: p.columnMajorArray) == p)
        #expect(simd_float4x4(columnMajor: [1, 2]) == nil)
    }
}

@Suite("Sampling grid")
struct SamplingTests {
    let box = NormalizedBox(x0: 0.2, y0: 0.4, x1: 0.6, y1: 0.8)

    @Test("3×3 over the central 60 % of the box")
    func central() {
        let pts = SamplingGrid.points(in: box, floorBiased: false)
        #expect(pts.count == 9)
        let xs = Set(pts.map { ($0.x * 1000).rounded() }), ys = Set(pts.map { ($0.y * 1000).rounded() })
        #expect(xs == [280, 400, 520])
        #expect(ys == [480, 600, 720])
    }

    @Test("Floor-level features bias the rows toward the lower half")
    func floorBias() {
        let pts = SamplingGrid.points(in: box, featureType: "stairs")
        #expect(Set(pts.map { ($0.y * 1000).rounded() }) == [600, 680, 760])
        #expect(pts.allSatisfy { $0.y >= box.center.y && box.contains($0) })
        for f in ["stairs", "step", "threshold", "curb_ramp", "raised_curb", "ramp", "surface"] {
            #expect(SpatialFeatureType.isFloorLevel(f))
        }
        #expect(!SpatialFeatureType.isFloorLevel("door"))
        #expect(SamplingGrid.points(in: box, featureType: "door") == SamplingGrid.points(in: box, floorBiased: false))
    }

    @Test("Boxes from the API are validated")
    func boxValidation() {
        #expect(NormalizedBox(bbox: [0.31, 0.42, 0.78, 0.97]) != nil)
        #expect(NormalizedBox(bbox: [0.5, 0.42, 0.4, 0.97]) == nil)
        #expect(NormalizedBox(bbox: [0, 0, 1.2, 1]) == nil)
        #expect(NormalizedBox(bbox: [0, 0, 1]) == nil)
        #expect(NormalizedBox(bbox: [0, .nan, 1, 1]) == nil)
    }
}

@Suite("Depth sampling, aggregation and validation")
struct AggregationTests {
    /// Portrait keyframe 1.5 m above the floor, facing a wall 3 m away.
    let geometry = KeyframeGeometry(
        cameraTransform: portraitPose(at: SIMD3(0, 1.5, 0)),
        intrinsics: intrinsics,
        imageTransform: .forUpload(sensorSize: sensor, orientation: .right)
    )

    /// Depth map of a fronto-parallel wall at `z` metres.
    func wall(at z: Float, confidence: UInt8 = 2) -> DepthSnapshot {
        let size = PixelSize(width: 256, height: 192)
        return DepthSnapshot(
            size: size,
            depth: Array(repeating: z, count: 256 * 192),
            confidence: Array(repeating: confidence, count: 256 * 192)
        )
    }

    @Test("Tier A: wall depth → nine hits on the wall → placed inside the box")
    func depthPlacement() throws {
        let box = NormalizedBox(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.6)
        let samples = geometry.sensorSamples(box: box, featureType: "door")
        let hits = geometry.depthHits(samples: samples, depth: wall(at: 3))
        #expect(hits.count == 9)
        #expect(hits.allSatisfy { abs($0.z + 3) < 1e-4 })
        let center = try HitAggregation.aggregate(hits: hits, geometry: geometry, box: box).get()
        let projected = geometry.projectToNormalizedUpright(worldPoint: center)!
        #expect(near(projected, box.center, 0.01))
    }

    @Test("Low-confidence depth is ignored → too few hits")
    func lowConfidence() {
        let box = NormalizedBox(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.6)
        let hits = geometry.depthHits(samples: geometry.sensorSamples(box: box, featureType: "door"), depth: wall(at: 3, confidence: 0))
        #expect(hits.isEmpty)
        #expect(HitAggregation.aggregate(hits: hits, geometry: geometry, box: box) == .failure(.tooFewHits))
        // Medium confidence is accepted.
        #expect(geometry.depthHits(samples: [ImagePoint(960, 720)], depth: wall(at: 3, confidence: 1)).count == 1)
    }

    @Test("Depth lookup scales sensor pixels to the depth map and rejects outside / invalid values")
    func depthLookup() {
        var values = Array(repeating: Float(1), count: 4 * 3)
        values[1 * 4 + 3] = 7     // depth pixel (3, 1)
        values[0] = .nan
        let d = DepthSnapshot(size: PixelSize(width: 4, height: 3), depth: values, confidence: nil)
        let s = PixelSize(width: 400, height: 300)
        #expect(d.depth(atSensorPixel: ImagePoint(350, 150), sensorSize: s) == 7)
        #expect(d.depth(atSensorPixel: ImagePoint(10, 10), sensorSize: s) == nil)
        #expect(d.depth(atSensorPixel: ImagePoint(-1, 10), sensorSize: s) == nil)
        #expect(d.depth(atSensorPixel: ImagePoint(400, 10), sensorSize: s) == nil)
    }

    @Test("Rejects fewer than 3 of 9 hits")
    func tooFew() {
        let box = NormalizedBox(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.6)
        let hits = Array(geometry.depthHits(samples: geometry.sensorSamples(box: box, featureType: "door"), depth: wall(at: 3)).prefix(2))
        #expect(HitAggregation.aggregate(hits: hits, geometry: geometry, box: box) == .failure(.tooFewHits))
        #expect(HitAggregation.aggregate(hits: Array(hits.prefix(2)) + [hits[0]], geometry: geometry, box: box).isSuccess)
    }

    @Test("Rejects a spread over 1 m")
    func spread() {
        let box = NormalizedBox(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.6)
        let samples = geometry.sensorSamples(box: box, featureType: "door")
        var hits = geometry.depthHits(samples: samples, depth: wall(at: 3))
        hits[8] = geometry.worldPoint(sensorPixel: samples[8], depth: 6)   // one sample through to a far wall
        #expect(HitAggregation.aggregate(hits: hits, geometry: geometry, box: box) == .failure(.spreadTooLarge))
    }

    @Test("Rejects distances outside 0.3–8 m")
    func distance() {
        let box = NormalizedBox(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.6)
        let samples = geometry.sensorSamples(box: box, featureType: "door")
        let near = geometry.depthHits(samples: samples, depth: wall(at: 0.2))
        #expect(HitAggregation.aggregate(hits: near, geometry: geometry, box: box) == .failure(.distanceOutOfRange))
        // A narrow box so that the far samples stay within the 1 m spread.
        let narrow = NormalizedBox(x0: 0.48, y0: 0.48, x1: 0.52, y1: 0.52)
        let far = geometry.depthHits(samples: geometry.sensorSamples(box: narrow, featureType: "door"), depth: wall(at: 9))
        #expect(HitAggregation.aggregate(hits: far, geometry: geometry, box: narrow) == .failure(.distanceOutOfRange))
        let ok = geometry.depthHits(samples: geometry.sensorSamples(box: narrow, featureType: "door"), depth: wall(at: 7.9))
        #expect(HitAggregation.aggregate(hits: ok, geometry: geometry, box: narrow).isSuccess)
    }

    @Test("Rejects a median that re-projects outside the box")
    func reprojection() {
        let box = NormalizedBox(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.6)
        // Hits that are consistent with each other but lie behind a different part of the image.
        let other = NormalizedBox(x0: 0.75, y0: 0.7, x1: 0.95, y1: 0.95)
        let hits = geometry.depthHits(samples: geometry.sensorSamples(box: other, featureType: "door"), depth: wall(at: 3))
        #expect(HitAggregation.aggregate(hits: hits, geometry: geometry, box: box) == .failure(.reprojectionOutsideBox))
    }

    @Test("Floor feature: raycast-like hits on the floor plane are placed at the floor")
    func floorPlane() throws {
        // Stairs box low in the portrait image; intersect each sample ray with the floor y = 0.
        let box = NormalizedBox(x0: 0.3, y0: 0.7, x1: 0.7, y1: 0.95)
        let hits = SamplingGrid.points(in: box, featureType: "stairs").compactMap { p -> SIMD3<Float>? in
            let ray = geometry.worldRay(normalizedUpright: p)
            guard ray.direction.y < 0 else { return nil }
            return ray.point(at: -ray.origin.y / ray.direction.y)
        }
        #expect(hits.count == 9)
        let center = try HitAggregation.aggregate(hits: hits, geometry: geometry, box: box).get()
        #expect(abs(center.y) < 1e-4)
        #expect(center.z < -0.5)
    }

    @Test("Median is component-wise")
    func median() {
        #expect(HitAggregation.median([SIMD3(0, 0, 0), SIMD3(1, 5, 2), SIMD3(9, 1, 1)]) == SIMD3(1, 1, 1))
        #expect(HitAggregation.median([SIMD3(0, 0, 0), SIMD3(2, 4, 6)]) == SIMD3(1, 2, 3))
        #expect(HitAggregation.median([]) == nil)
    }
}

@Suite("Staleness, epoch and motion")
struct SessionRuleTests {
    func check(epoch: Int = 3, tracking: TrackingStateCode = .normal, age: TimeInterval = 5, current: Int = 3, lens: Bool = true) -> NotPlacedReason? {
        KeyframeStaleness.check(
            captureEpoch: epoch, trackingAtCapture: tracking, capturedAtUptime: 1000,
            currentEpoch: current, now: 1000 + age, isLensActive: lens
        )
    }

    @Test("Staleness rules (09 §3.4)")
    func staleness() {
        #expect(check() == nil)
        #expect(check(current: 4) == .epochChanged)
        #expect(check(tracking: .limitedExcessiveMotion) == .trackingNotNormalAtCapture)
        #expect(check(age: 60) == nil)
        #expect(check(age: 60.5) == .responseTooLate)
        #expect(check(lens: false) == .lensLeft)
    }

    @Test("Epoch increments on reset, interruption and on entering relocalising")
    func epoch() {
        var e = SessionEpochTracker()
        e.trackingChanged(to: .limitedInitializing)
        e.trackingChanged(to: .normal)
        #expect(e.epoch == 0)
        let entered = e.trackingChanged(to: .limitedRelocalizing)
        let stayed = e.trackingChanged(to: .limitedRelocalizing)
        #expect(entered)
        #expect(!stayed)
        e.trackingChanged(to: .normal)
        #expect(e.epoch == 1)
        e.sessionWasInterrupted()
        e.sessionWasReset()
        #expect(e.epoch == 3)
    }

    @Test("Moving > 0.8 m/s for 2 s sets isMovingTooFast; 1 s of slow movement clears it")
    func motion() {
        var m = MotionSpeedEstimator()
        var t = 0.0, x: Float = 0
        // Walking at 1.2 m/s, 60 Hz.
        while t < 1.9 { t += 1.0 / 60; x += 1.2 / 60; m.add(position: SIMD3(x, 0, 0), at: t) }
        #expect(!m.isMovingTooFast)
        #expect(abs(m.speed - 1.2) < 0.05)
        while t < 2.6 { t += 1.0 / 60; x += 1.2 / 60; m.add(position: SIMD3(x, 0, 0), at: t) }
        #expect(m.isMovingTooFast)
        // Standing still.
        while t < 3.4 { t += 1.0 / 60; m.add(position: SIMD3(x, 0, 0), at: t) }
        #expect(m.isMovingTooFast)
        while t < 4.6 { t += 1.0 / 60; m.add(position: SIMD3(x, 0, 0), at: t) }
        #expect(!m.isMovingTooFast)
        #expect(m.speed < 0.01)
    }

    @Test("Short bursts and slow pans do not trigger the warning")
    func motionBursts() {
        var m = MotionSpeedEstimator()
        var t = 0.0, x: Float = 0
        for i in 0..<600 {   // 10 s: 1 s fast, 1 s still, alternating
            t += 1.0 / 60
            if (i / 60) % 2 == 0 { x += 1.5 / 60 }
            m.add(position: SIMD3(x, 0, 0), at: t)
            #expect(!m.isMovingTooFast)
        }
    }

    @Test("Wire strings match @accesslens/contracts")
    func wireStrings() {
        #expect(DeviceTier.allCases.map(\.rawValue) == ["lidar", "ar", "photo_only"])
        #expect(TrackingStateCode.allCases.map(\.rawValue) == [
            "normal", "limited_initializing", "limited_excessive_motion",
            "limited_insufficient_features", "limited_relocalizing", "not_available",
        ])
        #expect(PlacementMethod.allCases.map(\.rawValue) == ["auto_depth", "auto_raycast", "user_tap"])
        #expect(FrameOrientation.allCases.map(\.rawValue) == ["up", "right", "down", "left"])
    }
}

extension Result {
    var isSuccess: Bool { if case .success = self { true } else { false } }
}
