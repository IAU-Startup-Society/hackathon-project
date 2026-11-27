import CoreGraphics
import Foundation
import simd
import Testing
@testable import SpatialKit

/// A Tier B keyframe: portrait, camera 1.4 m above the floor at the origin, looking along −z.
func keyframe(
    epoch: Int = 1,
    tracking: TrackingStateCode = .normal,
    timestamp: TimeInterval = 500,
    depth: DepthSnapshot? = nil,
    pose: simd_float4x4 = portraitPose(at: SIMD3(0, 1.4, 0))
) -> KeyframeContext {
    KeyframeContext(
        frameId: UUID(),
        geometry: KeyframeGeometry(cameraTransform: pose, intrinsics: intrinsics, imageTransform: .forUpload(sensorSize: sensor, orientation: .right)),
        epoch: epoch,
        trackingState: tracking,
        timestamp: timestamp,
        capturedAt: Date(),
        depth: depth,
        thumbnailJPEG: Data()
    )
}

/// Raycaster against the floor plane y = 0 and a wall plane z = −`wallZ`; nearest hit.
func planes(wallZ: Float = 4) -> RegionAnchoring.Raycast {
    { ray in
        var hits: [Float] = []
        if ray.direction.y < -1e-4 { hits.append(-ray.origin.y / ray.direction.y) }
        if ray.direction.z < -1e-4 { hits.append((-wallZ - ray.origin.z) / ray.direction.z) }
        return hits.filter { $0 > 0 }.min().map { ray.point(at: $0) }
    }
}

@Suite("Region anchoring (resolver logic)")
struct RegionAnchoringTests {
    func resolve(_ ctx: KeyframeContext, box: NormalizedBox, feature: String = "stairs", epoch: Int = 1, now: TimeInterval = 510,
                 lens: Bool = true, raycast: RegionAnchoring.Raycast? = planes()) -> AnchorResolution {
        RegionAnchoring.resolve(context: ctx, box: box, featureType: feature, currentEpoch: epoch, now: now, isLensActive: lens, raycast: raycast)
    }

    let stairsBox = NormalizedBox(x0: 0.3, y0: 0.7, x1: 0.7, y1: 0.95)

    @Test("Tier B: keyframe rays hit the floor → auto_raycast at the floor, re-projecting into the box")
    func raycastPlacement() throws {
        let ctx = keyframe()
        let result = resolve(ctx, box: stairsBox)
        guard case .placed(let transform, let method) = result else { Issue.record("not placed: \(result)"); return }
        #expect(method == .autoRaycast)
        #expect(abs(transform.translation.y) < 1e-3)
        let p = try #require(ctx.geometry.projectToNormalizedUpright(worldPoint: transform.translation))
        #expect(stairsBox.contains(p))
        // Identity rotation, translation only.
        #expect(transform.columns.0 == SIMD4(1, 0, 0, 0) && transform.columns.1 == SIMD4(0, 1, 0, 0))
    }

    @Test("The keyframe pose is used, not wherever the camera is now")
    func keyframePoseUsed() throws {
        // Keyframe taken 2 m to the right, yawed: the placement follows that pose.
        var pose = simd_float4x4(simd_quatf(angle: .pi / 6, axis: SIMD3(0, 1, 0))) * portraitPose()
        pose.columns.3 = SIMD4(2, 1.4, 0, 1)
        let ctx = keyframe(pose: pose)
        guard case .placed(let t, _) = resolve(ctx, box: stairsBox) else { Issue.record("not placed"); return }
        let p = try #require(ctx.geometry.projectToNormalizedUpright(worldPoint: t.translation))
        #expect(stairsBox.contains(p, margin: 0.02))
        #expect(t.translation.x < 2)   // yawed left (+30° about y turns −z toward −x)
    }

    @Test("Tier A: depth wins (auto_depth); rejected depth falls back to raycasts")
    func depthThenRaycast() {
        let wall = DepthSnapshot(size: PixelSize(width: 256, height: 192), depth: Array(repeating: 3, count: 256 * 192), confidence: Array(repeating: 2, count: 256 * 192))
        let doorBox = NormalizedBox(x0: 0.35, y0: 0.3, x1: 0.65, y1: 0.6)
        #expect(resolve(keyframe(depth: wall), box: doorBox, feature: "door").method == .autoDepth)
        let lowConfidence = DepthSnapshot(size: wall.size, depth: wall.depth, confidence: Array(repeating: 0, count: 256 * 192))
        #expect(resolve(keyframe(depth: lowConfidence), box: doorBox, feature: "door").method == .autoRaycast)
        #expect(resolve(keyframe(depth: lowConfidence), box: doorBox, feature: "door", raycast: nil) == .notPlaced(.tooFewHits))
        #expect(resolve(keyframe(), box: doorBox, feature: "door", raycast: nil) == .notPlaced(.arUnavailable))
    }

    @Test("Staleness refuses automatic placement")
    func staleness() {
        #expect(resolve(keyframe(), box: stairsBox, epoch: 2) == .notPlaced(.epochChanged))
        #expect(resolve(keyframe(tracking: .limitedInsufficientFeatures), box: stairsBox) == .notPlaced(.trackingNotNormalAtCapture))
        #expect(resolve(keyframe(), box: stairsBox, now: 561) == .notPlaced(.responseTooLate))
        #expect(resolve(keyframe(), box: stairsBox, lens: false) == .notPlaced(.lensLeft))
    }

    @Test("No surfaces → too few hits; mixed floor/far wall → spread too large")
    func failures() {
        #expect(resolve(keyframe(), box: stairsBox, raycast: { _ in nil }) == .notPlaced(.tooFewHits))
        // A box straddling the floor/wall edge: some rays hit the floor near the feet, others the wall 30 m away.
        let tall = NormalizedBox(x0: 0.3, y0: 0.2, x1: 0.7, y1: 0.95)
        #expect(resolve(keyframe(), box: tall, feature: "accessible_parking", raycast: planes(wallZ: 30)) == .notPlaced(.spreadTooLarge))
    }

    /// Floor only (y = 0): what a non-LiDAR device often has in front of a door it has not detected as a plane.
    var floorOnly: RegionAnchoring.Raycast { { ray in
        ray.direction.y < -1e-4 ? ray.point(at: -ray.origin.y / ray.direction.y) : nil
    } }
    let doorBox = NormalizedBox(x0: 0.35, y0: 0.3, x1: 0.65, y1: 0.75)

    @Test("Upright feature with no detectable face: the bottom edge (floor contact) places it")
    func uprightBaseFallback() throws {
        let ctx = keyframe()
        let result = resolve(ctx, box: doorBox, feature: "door", raycast: floorOnly)
        guard case .placed(let t, let method) = result else { Issue.record("not placed: \(result)"); return }
        #expect(method == .autoRaycast)
        #expect(abs(t.translation.y) < 1e-3) // on the floor, at the door's foot
        let p = try #require(ctx.geometry.projectToNormalizedUpright(worldPoint: t.translation))
        #expect(doorBox.contains(p, margin: 0.02))
        #expect(p.y > 0.85 * doorBox.y1) // near the bottom edge of the box
    }

    @Test("The base fallback is for upright features only")
    func baseFallbackOnlyUpright() {
        #expect(resolve(keyframe(), box: doorBox, feature: "accessible_parking", raycast: floorOnly).method == nil)
        #expect(resolve(keyframe(), box: doorBox, feature: "entrance", raycast: floorOnly).method == .autoRaycast)
    }
}

@Suite("Marker dedupe and limits")
struct MarkerRegistryTests {
    @Test("Same type within 0.75 m merges; other type or farther adds")
    func dedupe() {
        var r = MarkerRegistry()
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let first = r.insert(observationId: a, featureType: "stairs", position: SIMD3(0, 0, -2), method: .autoRaycast).outcome
        guard case .success(.added(let m1)) = first else { Issue.record("not added"); return }
        #expect(r.insert(observationId: b, featureType: "stairs", position: SIMD3(0.5, 0, -2.5), method: .autoRaycast).outcome == .success(.merged(markerId: m1)))
        if case .success(.added) = r.insert(observationId: c, featureType: "handrail", position: SIMD3(0.1, 0, -2), method: .autoRaycast).outcome {} else { Issue.record("handrail should add") }
        if case .success(.added) = r.insert(observationId: d, featureType: "stairs", position: SIMD3(0, 0, -2.8), method: .userTap).outcome {} else { Issue.record("0.8 m away should add") }
        #expect(r.markers.count == 3)
        #expect(r.marker(id: m1)?.observationIds == [a, b])
    }

    @Test("At most 20 markers")
    func limit() {
        var r = MarkerRegistry()
        for i in 0..<20 {
            _ = r.insert(observationId: UUID(), featureType: "door", position: SIMD3(Float(i) * 2, 0, 0), method: .autoDepth)
        }
        #expect(r.insert(observationId: UUID(), featureType: "door", position: SIMD3(100, 0, 0), method: .autoDepth).outcome == .failure(.markerLimitReached))
        // Merging still works at the limit.
        if case .success(.merged) = r.insert(observationId: UUID(), featureType: "door", position: SIMD3(0.1, 0, 0), method: .autoDepth).outcome {} else { Issue.record("merge at limit") }
    }

    @Test("Removing the last observation removes the marker; re-placing moves it")
    func removeAndMove() {
        var r = MarkerRegistry()
        let a = UUID(), b = UUID()
        let m = r.insert(observationId: a, featureType: "ramp", position: .zero, method: .autoRaycast).outcome
        _ = r.insert(observationId: b, featureType: "ramp", position: SIMD3(0.2, 0, 0), method: .autoRaycast)
        #expect(r.remove(observationId: a) == nil)
        #expect(r.markers.count == 1)
        let moved = r.insert(observationId: b, featureType: "ramp", position: SIMD3(5, 0, 0), method: .userTap)
        #expect(moved.emptied == (try? m.get())?.markerId)
        #expect(r.markers.count == 1)
        #expect(r.marker(containing: b)?.method == .userTap)
        #expect(r.remove(observationId: b) != nil)
        #expect(r.markers.isEmpty)
    }

    @Test("Anchor record exports column-major transform and wire strings")
    func record() {
        let rec = AnchorRecord(observationId: UUID(), arSessionId: UUID(), transform: SpatialMath.translation(SIMD3(1, 2, 3)), placementMethod: .userTap, trackingState: .normal)
        #expect(rec.transform == [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1, 2, 3, 1])
        #expect(rec.placementMethod.rawValue == "user_tap")
        #expect(rec.frameKind == "ar_session")
    }
}

@Suite("Label projection")
struct LabelProjectionTests {
    let bounds = CGRect(x: 0, y: 0, width: 400, height: 800)

    @Test("Hidden behind the camera and off-screen; shown otherwise")
    func visibility() {
        let camera = matrix_identity_float4x4   // looking along −z
        let project: (SIMD3<Float>) -> CGPoint? = { p in CGPoint(x: 200 + CGFloat(p.x / -p.z) * 400, y: 400 - CGFloat(p.y / -p.z) * 400) }
        #expect(LabelProjection.viewPoint(world: SIMD3(0, 0, -2), cameraTransform: camera, bounds: bounds, project: project) == CGPoint(x: 200, y: 400))
        // Behind: the naive projection would land on-screen (mirrored), but camera-space z hides it.
        #expect(LabelProjection.viewPoint(world: SIMD3(0, 0, 2), cameraTransform: camera, bounds: bounds, project: project) == nil)
        #expect(LabelProjection.viewPoint(world: SIMD3(3, 0, -2), cameraTransform: camera, bounds: bounds, project: project) == nil)
        #expect(LabelProjection.viewPoint(world: SIMD3(0, 0, -2), cameraTransform: camera, bounds: bounds, project: { _ in nil }) == nil)
        #expect(LabelProjection.viewPoint(world: SIMD3(0.26, 0, -2), cameraTransform: camera, bounds: bounds, margin: 20, project: project) != nil)
    }

    @Test("Throttle fires at ~30 Hz on a 60 Hz frame clock")
    func throttle() {
        var t = Throttle(hz: 30)
        var fired = 0
        for i in 0..<120 { if t.shouldFire(at: Double(i) / 60) { fired += 1 } }
        #expect(fired == 60)
    }
}

@Suite("Session controller on the Simulator")
@MainActor
struct SessionControllerSimulatorTests {
    @Test("Simulator reports photo_only and every AR call is a safe no-op")
    func photoOnly() async {
        #if targetEnvironment(simulator)
        #expect(DeviceTier.detect() == .photoOnly)
        #endif
        let controller = ARSessionController(tier: .photoOnly)
        controller.start()
        #expect(controller.isLensActive)
        #expect(!controller.isRunning)
        #expect(controller.trackingState == .notAvailable)
        await #expect(throws: SpatialCaptureError.arUnavailable) { _ = try await controller.captureKeyframe() }
        #expect(controller.placeAtCentre(observationId: UUID(), featureType: "door") == .notPlaced(.arUnavailable))
        #expect(controller.placeByTap(observationId: UUID(), featureType: "door", at: .zero) == .notPlaced(.arUnavailable))
        #expect(await controller.placeFinding(observationId: UUID(), featureType: "door", bbox: [0, 0, 1, 1], frameId: UUID()) == .notPlaced(.arUnavailable))
        controller.pause()
        controller.resume()
        controller.leaveLens()
        #expect(!controller.isLensActive)
        #expect(controller.markers.markers.isEmpty)
    }

    @Test("Interface orientation → upload orientation")
    func orientation() {
        #expect(FrameOrientation(interfaceOrientation: .portrait) == .right)
        #expect(FrameOrientation(interfaceOrientation: .landscapeRight) == .up)
        #expect(FrameOrientation(interfaceOrientation: .landscapeLeft) == .down)
        #expect(FrameOrientation(interfaceOrientation: .portraitUpsideDown) == .left)
        #expect(FrameOrientation(interfaceOrientation: .unknown) == .right)
    }
}
