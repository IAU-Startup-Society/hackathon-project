import CoreGraphics
import Domain
import Foundation
import simd
@testable import SpatialKit
import Testing

// Live 2.0 pure logic: instance extraction, contours, tracking, traversability, projection (docs/live-2/05).

private let labels = ["--", "person", "chair", "floor (other)", "wall (other)", "stairs", "mystery thing", "towel"]
private let FLOOR: UInt16 = 3, WALL: UInt16 = 4, CHAIR: UInt16 = 2, STAIRS: UInt16 = 5, MYSTERY: UInt16 = 6

/// Builds a map: floor everywhere below `horizon`, wall above, then paints rectangles.
private func scene(w: Int = 40, h: Int = 40, horizon: Int = 15, rects: [(UInt16, Int, Int, Int, Int)]) -> SegmentationMap {
    var c = [UInt16](repeating: FLOOR, count: w * h)
    for y in 0..<horizon { for x in 0..<w { c[y * w + x] = WALL } }
    for (cls, x0, y0, x1, y1) in rects { for y in y0...y1 { for x in x0...x1 { c[y * w + x] = cls } } }
    return SegmentationMap(width: w, height: h, classes: c)
}

private let extractor = InstanceExtractor(labelMap: SegmentationLabelMap(labels: labels))

private func frame(t: TimeInterval, session: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!) -> LiveFrameContext {
    LiveFrameContext(
        sessionID: session, timestamp: t, orientation: .right, sensorSize: PixelSize(width: 1920, height: 1440),
        intrinsics: CameraIntrinsics(fx: 1400, fy: 1400, cx: 960, cy: 720), cameraTransform: matrix_identity_float4x4,
        trackingState: .normal, hasSceneDepth: false
    )
}

@Suite("Live 2.0 — labels and instances")
struct LiveInstanceTests {
    @Test func labelRolesKeepUnknownObjectsAndDropBackground() {
        let m = SegmentationLabelMap(labels: labels)
        #expect(m.role(of: 2) == .object(.chair))
        #expect(m.role(of: 3) == .walkable)
        #expect(m.role(of: 4) == .background)
        #expect(m.role(of: 7) == .background) // towel
        #expect(m.role(of: 6) == .object(.unknownObject)) // an unmapped label is not discarded
        #expect(m.role(of: 99) == .background)
    }

    @Test func chairOnFloorBecomesOneInstanceWithFootprint() {
        let inst = extractor.extract(scene(rects: [(CHAIR, 15, 20, 24, 32)]))
        #expect(inst.count == 1)
        let c = inst[0]
        #expect(c.objectClass == .chair)
        #expect(c.floorContact == 1)
        #expect(c.mask.pixelCount == 10 * 13)
        #expect(abs(c.rect.x0 - 15.0 / 40) < 1e-9 && abs(c.rect.y1 - 33.0 / 40) < 1e-9)
        #expect(abs(c.footprint.center.x - 0.5) < 0.02)
        #expect(!c.touchesBorder)
    }

    @Test func twoSeparateChairsAreTwoInstances_touchingOnesMerge() {
        let apart = extractor.extract(scene(rects: [(CHAIR, 2, 20, 8, 30), (CHAIR, 25, 20, 31, 30)]))
        #expect(apart.count == 2)
        let touching = extractor.extract(scene(rects: [(CHAIR, 2, 20, 8, 30), (CHAIR, 9, 20, 15, 30)]))
        #expect(touching.count == 1) // documented limit of semantic segmentation
    }

    @Test func tinyRegionsAreIgnored() {
        #expect(extractor.extract(scene(rects: [(CHAIR, 10, 20, 10, 20)])).isEmpty)
    }

    @Test func unknownObjectNeedsFloorContactAndModestSize() {
        let onFloor = extractor.extract(scene(rects: [(MYSTERY, 18, 25, 22, 30)]))
        #expect(onFloor.first?.objectClass == .unknownObject)
        // On the wall (no floor below): dropped.
        let onWall = extractor.extract(scene(rects: [(MYSTERY, 18, 2, 22, 6)]))
        #expect(onWall.isEmpty)
        // Huge: dropped (likely mislabelled background).
        let huge = extractor.extract(scene(rects: [(MYSTERY, 0, 10, 39, 37)]))
        #expect(huge.isEmpty)
    }

    @Test func contourKeepsTheGapBetweenLegs() {
        // A "chair": seat on top, two legs with a gap between them.
        var rects: [(UInt16, Int, Int, Int, Int)] = [(CHAIR, 10, 18, 25, 22)]
        rects.append((CHAIR, 10, 23, 12, 32))
        rects.append((CHAIR, 23, 23, 25, 32))
        let inst = extractor.extract(scene(rects: rects))
        #expect(inst.count == 1)
        let mask = inst[0].mask
        #expect(!mask.contains(17, 28)) // the gap is not filled
        let loops = MaskContour.loops(of: mask)
        #expect(loops.count == 1)
        // The outline goes up into the gap: it has the two inner corners under the seat (x = 13 and x = 23 at y = 23).
        #expect(loops[0].contains { $0 == SIMD2(13, 23) })
        #expect(loops[0].contains { $0 == SIMD2(23, 23) })
    }

    @Test func contourOfAHoleIsASecondLoop() {
        var c = [UInt16](repeating: FLOOR, count: 20 * 20)
        for y in 4...15 { for x in 4...15 { c[y * 20 + x] = CHAIR } }
        for y in 8...11 { for x in 8...11 { c[y * 20 + x] = FLOOR } }
        let inst = extractor.extract(SegmentationMap(width: 20, height: 20, classes: c))
        #expect(MaskContour.loops(of: inst[0].mask).count == 2)
    }
}

@Suite("Live 2.0 — tracking")
struct LiveTrackingTests {
    @Test func stableIdsAcrossFramesAndConfirmation() {
        var tracker = ObjectTracker()
        let a = extractor.extract(scene(rects: [(CHAIR, 15, 20, 24, 32)]))
        tracker.update(instances: a, frame: frame(t: 0))
        #expect(tracker.tracks.count == 1)
        #expect(!tracker.isVisible(tracker.tracks[0])) // one hit: not shown yet
        let b = extractor.extract(scene(rects: [(CHAIR, 16, 20, 25, 32)]))
        tracker.update(instances: b, frame: frame(t: 0.1))
        #expect(tracker.tracks.count == 1)
        #expect(tracker.tracks[0].id == 1)
        #expect(tracker.isVisible(tracker.tracks[0]))
    }

    @Test func removedChairDisappearsQuickly() {
        var tracker = ObjectTracker()
        let a = extractor.extract(scene(rects: [(CHAIR, 15, 20, 24, 32)]))
        tracker.update(instances: a, frame: frame(t: 0))
        tracker.update(instances: a, frame: frame(t: 0.1))
        tracker.update(instances: [], frame: frame(t: 0.2))
        // Missed once: kept for association but not drawn (no stale mask on screen).
        #expect(tracker.tracks.count == 1)
        #expect(!tracker.isVisible(tracker.tracks[0]))
        tracker.update(instances: [], frame: frame(t: 0.3))
        tracker.update(instances: [], frame: frame(t: 0.4))
        #expect(tracker.tracks.isEmpty)
    }

    @Test func expiresByAgeEvenWithFewFrames() {
        var tracker = ObjectTracker()
        let a = extractor.extract(scene(rects: [(CHAIR, 15, 20, 24, 32)]))
        tracker.update(instances: a, frame: frame(t: 0))
        tracker.update(instances: [], frame: frame(t: 2))
        #expect(tracker.tracks.isEmpty)
    }

    @Test func leavingTheFieldOfViewDropsTheTrack() {
        var tracker = ObjectTracker()
        let a = extractor.extract(scene(rects: [(CHAIR, 15, 20, 24, 32)]))
        tracker.update(instances: a, frame: frame(t: 0))
        tracker.update(instances: [], frame: frame(t: 0.1), predict: { UprightPoint($0.x + 2, $0.y) })
        #expect(tracker.tracks.isEmpty)
    }

    @Test func newSessionStartsClean() {
        var tracker = ObjectTracker()
        let a = extractor.extract(scene(rects: [(CHAIR, 15, 20, 24, 32)]))
        tracker.update(instances: a, frame: frame(t: 0))
        tracker.update(instances: [], frame: frame(t: 0.1, session: UUID()))
        #expect(tracker.tracks.isEmpty)
    }

    @Test func motionPredictionKeepsIdWhenCameraTurns() {
        var tracker = ObjectTracker()
        tracker.update(instances: extractor.extract(scene(rects: [(CHAIR, 5, 20, 11, 32)])), frame: frame(t: 0))
        // Camera turned: the chair moved 15 px (0.375) right in the image; prediction says so.
        tracker.update(
            instances: extractor.extract(scene(rects: [(CHAIR, 20, 20, 26, 32)])), frame: frame(t: 0.1),
            predict: { UprightPoint($0.x + 0.375, $0.y) }
        )
        #expect(tracker.tracks.count == 1)
        #expect(tracker.tracks[0].hits == 2)
    }
}

@Suite("Live 2.0 — traversability and personalisation")
struct LiveTraversabilityTests {
    let engine = TraversabilityEngine()
    let wheelchair = MobilityNeeds(stepFreeRequired: true, clearWidthM: 0.8, profileName: "Wheelchair")
    let cane = MobilityNeeds(stepFreeRequired: false, handrailPreferred: true, profileName: "Cane")

    func input(_ cls: LiveObjectClass = .chair, ground: GroundRelation?, footprint: GroundFootprint? = nil,
               semantic: SemanticHint? = nil, confirmed: Bool = true, tracking: Bool = true) -> TraversabilityInput {
        TraversabilityInput(objectClass: cls, ground: ground, footprint: footprint, floorContact: footprint == nil ? 0 : 1,
                            semantic: semantic, confirmed: confirmed, trackingNormal: tracking)
    }

    @Test func sameChairCentreVersusEdgeVersusAside() {
        let centre = engine.assess(input(ground: GroundRelation(forwardM: 1.5, lateralMinM: -0.2, lateralMaxM: 0.2, quality: .measuredPlane)), needs: wheelchair)
        #expect(centre.state == .observedObstruction)
        #expect(centre.has(.inEstimatedPath) && centre.has(.clearanceNotMeasured) && centre.has(.directionFromCameraOnly))
        let edge = engine.assess(input(ground: GroundRelation(forwardM: 1.5, lateralMinM: 0.5, lateralMaxM: 0.8, quality: .measuredPlane)), needs: wheelchair)
        #expect(edge.state == .potentialBarrier)
        #expect(edge.has(.atPathEdge))
        let aside = engine.assess(input(ground: GroundRelation(forwardM: 1.5, lateralMinM: 1.5, lateralMaxM: 1.9, quality: .measuredPlane)), needs: wheelchair)
        #expect(aside.state == .outsideEstimatedPath)
    }

    @Test func changingTheWidthChangesTheAssessmentOfTheSameChair() {
        let g = GroundRelation(forwardM: 1.2, lateralMinM: 0.55, lateralMaxM: 0.9, quality: .measuredPlane)
        let narrow = engine.assess(input(ground: g), needs: MobilityNeeds(clearWidthM: 0.7))
        let wide = engine.assess(input(ground: g), needs: MobilityNeeds(clearWidthM: 1.2))
        #expect(narrow.state == .potentialBarrier) // edge
        #expect(wide.state == .observedObstruction) // inside a wider corridor
    }

    @Test func stairsDependOnTheProfile() {
        let g = GroundRelation(forwardM: 2, lateralMinM: -0.6, lateralMaxM: 0.6, quality: .measuredPlane)
        let w = engine.assess(input(.stairs, ground: g), needs: wheelchair)
        #expect(w.state == .observedObstruction && w.has(.levelChangeNeedsStepFree))
        let c = engine.assess(input(.stairs, ground: g), needs: cane)
        #expect(c.state == .potentialBarrier && c.has(.levelChange))
    }

    @Test func noMetricGeometryMeansPotentialNotObserved() {
        let f = GroundFootprint(left: UprightPoint(0.42, 0.8), right: UprightPoint(0.58, 0.8), center: UprightPoint(0.5, 0.8))
        let a = engine.assess(input(ground: nil, footprint: f), needs: wheelchair)
        #expect(a.state == .potentialBarrier)
        #expect(a.geometry == .imageOnly && a.has(.imageOnly) && a.has(.inEstimatedPath))
    }

    @Test func limitedTrackingNeverGivesObserved() {
        let g = GroundRelation(forwardM: 1.5, lateralMinM: -0.2, lateralMaxM: 0.2, quality: .measuredPlane)
        let f = GroundFootprint(left: UprightPoint(0.45, 0.8), right: UprightPoint(0.55, 0.8), center: UprightPoint(0.5, 0.8))
        let a = engine.assess(input(ground: g, footprint: f, tracking: false), needs: wheelchair)
        #expect(a.state == .potentialBarrier && a.has(.trackingLimited))
    }

    @Test func unknownObjectInPathIsPotentialUntilCorroborated() {
        let g = GroundRelation(forwardM: 1, lateralMinM: -0.1, lateralMaxM: 0.1, quality: .measuredPlane)
        let a = engine.assess(input(.unknownObject, ground: g), needs: .unspecified)
        #expect(a.state == .potentialBarrier && a.has(.unknownCategory))
        let s = SemanticHint(category: "box", pathRelation: .inWalkway, impact: .mayBlock, receivedAt: 0)
        let b = engine.assess(input(.unknownObject, ground: g, semantic: s), needs: .unspecified)
        #expect(b.state == .observedObstruction && b.has(.cloudSaysInWalkway))
    }

    @Test func notOnFloorAndNoGeometryIsUnknownNotClear() {
        let a = engine.assess(input(ground: nil), needs: wheelchair)
        #expect(a.state == .unknown && a.has(.notOnFloor))
    }

    @Test func cloudRelationOnlyRefinesWithoutMetricGeometry() {
        let g = GroundRelation(forwardM: 1.5, lateralMinM: -0.2, lateralMaxM: 0.2, quality: .measuredPlane)
        let away = SemanticHint(category: "chair", pathRelation: .away, impact: .noneApparent, receivedAt: 0)
        #expect(engine.assess(input(ground: g, semantic: away), needs: wheelchair).state == .observedObstruction)
        let f = GroundFootprint(left: UprightPoint(0.2, 0.8), right: UprightPoint(0.25, 0.8), center: UprightPoint(0.22, 0.8))
        #expect(engine.assess(input(ground: nil, footprint: f, semantic: away), needs: wheelchair).state == .outsideEstimatedPath)
    }

    @Test func notConfirmedYetStaysPotential() {
        let g = GroundRelation(forwardM: 1.5, lateralMinM: -0.2, lateralMaxM: 0.2, quality: .measuredPlane)
        #expect(engine.assess(input(ground: g, confirmed: false), needs: wheelchair).state == .potentialBarrier)
    }

    @Test func positiveFeatureOnlyFromEvidence() {
        let s = SemanticHint(category: "handrail", pathRelation: .atEdge, impact: .positive, receivedAt: 0)
        #expect(engine.assess(input(.unknownObject, ground: nil, semantic: s), needs: cane).state == .positiveFeature)
    }

    @Test func profileMappingFromAccessDNA() {
        let wheel = ProfileTemplate.template(.manualWheelchair).makeBody()
        let needs = MobilityNeeds(profile: wheel, name: "W")
        #expect(needs.stepFreeRequired)
        #expect(needs.clearWidthM == nil) // never guessed
        #expect(needs.corridorWidthM == MobilityNeeds.defaultAnalysisWidthM && !needs.widthIsPersonal)
        var custom = wheel
        custom.parameters.aidClearWidthCm = 75
        #expect(MobilityNeeds(profile: custom, name: nil).clearWidthM == 0.75)
        let caneNeeds = MobilityNeeds(profile: ProfileTemplate.template(.cane).makeBody(), name: nil)
        #expect(!caneNeeds.stepFreeRequired && caneNeeds.handrailPreferred)
        #expect(needs.cloudCodes.contains("step_free_required"))
    }

    @Test func headingFrameAndGroundRelation() {
        // Camera at origin looking down −z (identity), chair footprint 2 m ahead, 0.3 m to the right.
        let g = GroundRelation.make(
            worldPoints: [SIMD3(0.2, -1.3, -2), SIMD3(0.4, -1.3, -2.1)], cameraTransform: matrix_identity_float4x4, quality: .measuredPlane
        )!
        #expect(abs(g.forwardM - 2) < 1e-5)
        #expect(abs(g.lateralMinM - 0.2) < 1e-5 && abs(g.lateralMaxM - 0.4) < 1e-5)
        // Camera looking straight down: no heading.
        let down = simd_float4x4(simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0)))
        #expect(HeadingFrame(cameraTransform: down) == nil)
    }
}

@Suite("Live 2.0 — projection")
struct LiveProjectionTests {
    let k = CameraIntrinsics(fx: 1400, fy: 1400, cx: 960, cy: 720)
    let sensor = PixelSize(width: 1920, height: 1440)

    @Test func noRotationIsIdentityHomography() {
        let h = OverlayProjection.rotationHomography(intrinsics: k, from: matrix_identity_float4x4, to: matrix_identity_float4x4)
        for c in 0..<3 { for r in 0..<3 { #expect(abs(h[c][r] - (c == r ? 1 : 0)) < 1e-9) } }
    }

    @Test func turningLeftMovesContentRight() {
        let theta: Float = 0.1
        let to = simd_float4x4(simd_quatf(angle: theta, axis: SIMD3(0, 1, 0)))
        let h = OverlayProjection.rotationHomography(intrinsics: k, from: matrix_identity_float4x4, to: to)
        let p = h * SIMD3(960, 720, 1)
        #expect(abs(p.x / p.z - (960 + 1400 * Double(tan(theta)))) < 0.5)
        #expect(abs(p.y / p.z - 720) < 0.5)
    }

    @Test func uprightToSensorMatchesImageTransform() {
        let t = ImageTransform(orientation: .right, sensorSize: sensor, uploadSize: sensor.transposed)
        let a = OverlayProjection.uprightToSensorNormalized(.right)
        for q in [UprightPoint(0.2, 0.7), UprightPoint(0.9, 0.1)] {
            let m = a * SIMD3(q.x, q.y, 1)
            let e = t.normalizedSensor(fromNormalizedUpright: q)
            #expect(abs(m.x - e.x) < 1e-12 && abs(m.y - e.y) < 1e-12)
        }
        for o in [FrameOrientation.up, .down, .left] {
            let t2 = ImageTransform(orientation: o, sensorSize: sensor, uploadSize: sensor)
            let m = OverlayProjection.uprightToSensorNormalized(o) * SIMD3(0.3, 0.6, 1)
            let e = t2.normalizedSensor(fromNormalizedUpright: UprightPoint(0.3, 0.6))
            #expect(abs(m.x - e.x) < 1e-12 && abs(m.y - e.y) < 1e-12)
        }
    }

    @Test func portraitDisplayChainMapsCornersToTheView() {
        // A portrait display transform for `.right` that maps sensor-normalised (s,t) → view (1−t, s) with no crop.
        let d = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1, ty: 0)
        let proj = OverlayProjection(
            orientation: .right, sensorSize: sensor, intrinsics: k, maskCameraTransform: matrix_identity_float4x4,
            currentCameraTransform: matrix_identity_float4x4, displayTransform: d, viewSize: CGSize(width: 390, height: 520)
        )
        let tl = proj.apply(UprightPoint(0, 0)), br = proj.apply(UprightPoint(1, 1))
        #expect(abs(tl.x) < 1e-6 && abs(tl.y) < 1e-6)
        #expect(abs(br.x - 390) < 1e-6 && abs(br.y - 520) < 1e-6)
        // CA transform of a 448-pt layer gives the same corner.
        let ca = proj.caTransformComponents(contentSize: CGSize(width: 448, height: 448))
        let x = 448 * ca[0] + 448 * ca[4] + ca[12], y = 448 * ca[1] + 448 * ca[5] + ca[13], w = 448 * ca[3] + 448 * ca[7] + ca[15]
        #expect(abs(x / w - 390) < 1e-6 && abs(y / w - 520) < 1e-6)
    }

    @Test func uprightMotionIdentityWithoutRotation() {
        let f = OverlayProjection.uprightMotion(orientation: .right, sensorSize: sensor, intrinsics: k, from: matrix_identity_float4x4, to: matrix_identity_float4x4)
        let p = f(UprightPoint(0.3, 0.4))
        #expect(abs(p.x - 0.3) < 1e-9 && abs(p.y - 0.4) < 1e-9)
    }
}

@Suite("Live 2.0 — cloud scheduling and fusion")
struct LiveCloudTests {
    let pose = matrix_identity_float4x4

    @Test func firstFrameSendsThenWaitsForMinInterval() {
        var s = CloudScheduler()
        #expect(s.decide(now: 0, pose: pose, confirmedTrackIDs: []) == .send)
        let id = UUID()
        s.didSend(frameID: id, now: 0, pose: pose, trackIDs: [])
        #expect(s.decide(now: 1, pose: pose, confirmedTrackIDs: []) == .wait) // one in flight
        let ok = s.didSucceed(frameID: id)
        #expect(ok)
        #expect(s.decide(now: 1, pose: pose, confirmedTrackIDs: []) == .wait) // min interval
        #expect(s.decide(now: 4, pose: pose, confirmedTrackIDs: []) == .wait) // no scene change
        #expect(s.decide(now: 4, pose: pose, confirmedTrackIDs: [7]) == .send) // new object
        let turned = simd_float4x4(simd_quatf(angle: 0.3, axis: SIMD3(0, 1, 0)))
        #expect(s.decide(now: 4, pose: turned, confirmedTrackIDs: []) == .send) // camera turned
        #expect(s.decide(now: 10, pose: pose, confirmedTrackIDs: []) == .send) // periodic refresh
    }

    @Test func lateOrUnknownAnswersAreRejected() {
        var s = CloudScheduler()
        let a = UUID()
        s.didSend(frameID: a, now: 0, pose: pose, trackIDs: [])
        let wrong = s.didSucceed(frameID: UUID())
        #expect(!wrong)
        s.reset() // leaving Lens
        let late = s.didSucceed(frameID: a)
        #expect(!late)
    }

    @Test func failuresBackOffAndRetryAfterWins() {
        var s = CloudScheduler()
        let a = UUID()
        s.didSend(frameID: a, now: 0, pose: pose, trackIDs: [])
        s.didFail(frameID: a, now: 0, retryAfter: nil)
        #expect(s.decide(now: 4, pose: pose, confirmedTrackIDs: [1]) == .wait)
        #expect(s.decide(now: 5.1, pose: pose, confirmedTrackIDs: [1]) == .send)
        let b = UUID()
        s.didSend(frameID: b, now: 6, pose: pose, trackIDs: [])
        s.didFail(frameID: b, now: 6, retryAfter: 30)
        #expect(s.decide(now: 20, pose: pose, confirmedTrackIDs: [2]) == .wait)
        #expect(s.decide(now: 36.1, pose: pose, confirmedTrackIDs: [2]) == .send)
    }

    func snapshot(sentAt: TimeInterval = 10) -> CloudFrameSnapshot {
        CloudFrameSnapshot(
            frame: frame(t: sentAt),
            trackBoxes: [1: UprightRect(x0: 0.4, y0: 0.5, x1: 0.6, y1: 0.9), 2: UprightRect(x0: 0.0, y0: 0.5, x1: 0.15, y1: 0.8)],
            sentAt: sentAt
        )
    }

    @Test func associatesByTrackRefThenByBoxAndKeepsUnmatched() {
        let obs = [
            CloudObservationCode(trackRef: "t2", category: "chair", kind: "temporary_object", box: nil, pathRelation: "at_walkway_edge", impact: "may_narrow_passage"),
            CloudObservationCode(trackRef: nil, category: "box", kind: "temporary_object", box: [0.41, 0.52, 0.6, 0.88], pathRelation: "in_walkway", impact: "may_block_passage"),
            CloudObservationCode(trackRef: nil, category: "stairs", kind: "structural", box: nil, pathRelation: "unclear", impact: "level_change"),
        ]
        let out = CloudFusion.associate(obs, snapshot: snapshot(), liveTrackIDs: [1, 2], now: 11, isFixture: false)!
        #expect(out.hints[2]?.category == "chair" && out.hints[2]?.pathRelation == .atEdge)
        #expect(out.hints[1]?.category == "box" && out.hints[1]?.impact == .mayBlock)
        #expect(out.unmatched.map(\.category) == ["stairs"])
    }

    @Test func staleAnswersAndVanishedTracksAreNotPainted() {
        let obs = [CloudObservationCode(trackRef: "t1", category: "chair", kind: "temporary_object", box: nil, pathRelation: "in_walkway", impact: "may_block_passage")]
        #expect(CloudFusion.associate(obs, snapshot: snapshot(sentAt: 0), liveTrackIDs: [1], now: 7, isFixture: false) == nil)
        // Track 1 is gone now: the hint is not attached to anything (and nothing is drawn from the old box).
        let out = CloudFusion.associate(obs, snapshot: snapshot(), liveTrackIDs: [2], now: 11, isFixture: false)!
        #expect(out.hints.isEmpty && out.unmatched.count == 1)
    }
}

@Suite("Live 2.0 — stability and pacing")
struct LiveStabilityTests {
    func a(_ s: AssessmentState, forward: Double? = nil) -> Assessment {
        Assessment(state: s, reasons: [], forwardM: forward, lateralM: nil, geometry: .measuredPlane)
    }

    @Test func hysteresisNeedsTwoAgreeingFramesToChangeTheShownState() {
        var f = AssessmentFilter()
        #expect(f.update(a(.potentialBarrier)).state == .potentialBarrier) // first is shown at once
        #expect(f.update(a(.observedObstruction)).state == .potentialBarrier) // one frame: held
        #expect(f.update(a(.potentialBarrier)).state == .potentialBarrier) // flip back: pending cleared
        #expect(f.update(a(.observedObstruction)).state == .potentialBarrier)
        #expect(f.update(a(.observedObstruction)).state == .observedObstruction) // second agreeing frame
        // Same state: newest numbers shown immediately.
        #expect(f.update(a(.observedObstruction, forward: 1.2)).forwardM == 1.2)
        f.reset()
        #expect(f.update(a(.outsideEstimatedPath)).state == .outsideEstimatedPath) // profile change: immediate
    }

    @Test func floorPointsAreSmoothedButFollowAMovedObject() {
        let p = GroundTrackPoints(left: SIMD3(0, -1.4, -2), right: SIMD3(0.4, -1.4, -2), quality: .measuredPlane)
        var q = p
        q.left.x += 0.1
        let m = GroundTrackPoints.merge(old: p, new: q)!
        #expect(abs(m.left.x - 0.05) < 1e-6) // blended
        var moved = p
        moved.left.x += 1
        #expect(GroundTrackPoints.merge(old: p, new: moved)!.left.x == 1) // jumped: replaced
        let better = GroundTrackPoints(left: SIMD3(0, -1.4, -2), right: SIMD3(0.4, -1.4, -2), quality: .estimatedPlane)
        #expect(GroundTrackPoints.merge(old: better, new: p)!.quality == .measuredPlane)
        // Misses keep the last points for two frames, then drop them.
        var g: GroundTrackPoints? = p
        g = GroundTrackPoints.merge(old: g, new: nil)
        g = GroundTrackPoints.merge(old: g, new: nil)
        #expect(g != nil)
        g = GroundTrackPoints.merge(old: g, new: nil)
        #expect(g == nil)
    }

    @Test func groundRelationFollowsTheCurrentCamera() {
        let p = GroundTrackPoints(left: SIMD3(-0.2, -1.4, -2), right: SIMD3(0.2, -1.4, -2), quality: .measuredPlane)
        #expect(abs(p.relation(cameraTransform: matrix_identity_float4x4)!.forwardM - 2) < 1e-5)
        // Walk 1 m forward: the same chair is now 1 m ahead.
        var walked = matrix_identity_float4x4
        walked.columns.3 = SIMD4(0, 0, -1, 1)
        #expect(abs(p.relation(cameraTransform: walked)!.forwardM - 1) < 1e-5)
    }

    @Test func frameRateMeterAndLateFrames() {
        var m = FrameRateMeter()
        for i in 0..<61 { m.add(Double(i) / 60) }
        #expect(abs(m.fps - 60) < 0.5 && m.lateFrames == 0)
        m.add(1.0 + 0.1)
        #expect(m.lateFrames == 1)
    }

    @Test func adaptiveRateBacksOffWhenTheCameraDropsOrThePhoneHeatsUp() {
        var r = AdaptiveInferenceRate()
        #expect(abs(r.update(cameraFPS: 60, inferenceMs: 40, heat: .nominal) - 1.0 / 12) < 1e-9)
        let slower = r.update(cameraFPS: 40, inferenceMs: 40, heat: .nominal)
        #expect(slower > 1.0 / 12)
        #expect(r.update(cameraFPS: 60, inferenceMs: 40, heat: .serious) >= 0.5)
        // Never faster than the model returns frames.
        var s = AdaptiveInferenceRate()
        #expect(s.update(cameraFPS: 60, inferenceMs: 300, heat: .nominal) >= 0.3)
        #expect(Percentile.of([1, 2, 3, 4, 100], 0.5) == 3)
    }

    @Test func smallThingsOnTheFloorAreObjects_onTheTableTheyAreNot() {
        let lm = SegmentationLabelMap(labels: ["--", "bottle", "floor (other)", "dining table"])
        #expect(lm.role(of: 1) == .object(.unknownObject))
        let ex = InstanceExtractor(labelMap: lm)
        var c = [UInt16](repeating: 2, count: 40 * 40)
        for y in 25...30 { for x in 18...21 { c[y * 40 + x] = 1 } } // bottle on the floor
        #expect(ex.extract(SegmentationMap(width: 40, height: 40, classes: c)).first?.objectClass == .unknownObject)
        var t = [UInt16](repeating: 2, count: 40 * 40)
        for y in 15...30 { for x in 5...35 { t[y * 40 + x] = 3 } } // table
        for y in 10...14 { for x in 18...21 { t[y * 40 + x] = 1 } } // bottle on the table top: no floor under it
        #expect(!ex.extract(SegmentationMap(width: 40, height: 40, classes: t)).contains { $0.label == "bottle" })
    }
}

@Suite("Live 2.0 — evaluation-driven rules")
struct LiveEvalRuleTests {
    @Test func aChairCutByAThinOccluderIsOneObject_farApartChairsAreTwo() {
        var c = [UInt16](repeating: FLOOR, count: 100 * 100)
        for y in 50...80 { for x in 30...44 { c[y * 100 + x] = CHAIR } } // left half
        for y in 50...80 { for x in 46...60 { c[y * 100 + x] = CHAIR } } // right half, 1 px door frame between
        #expect(extractor.extract(SegmentationMap(width: 100, height: 100, classes: c)).count == 1)
        var d = [UInt16](repeating: FLOOR, count: 100 * 100)
        for y in 50...80 { for x in 10...24 { d[y * 100 + x] = CHAIR } }
        for y in 50...80 { for x in 60...74 { d[y * 100 + x] = CHAIR } }
        #expect(extractor.extract(SegmentationMap(width: 100, height: 100, classes: d)).count == 2)
    }

    @Test func doorsAndPeopleMustBeNearerInTheImageBeforeTheyCount() {
        let engine = TraversabilityEngine()
        let far = GroundFootprint(left: UprightPoint(0.45, 0.52), right: UprightPoint(0.55, 0.52), center: UprightPoint(0.5, 0.52))
        let input = { (c: LiveObjectClass) in
            TraversabilityInput(objectClass: c, ground: nil, footprint: far, floorContact: 1, semantic: nil, confirmed: true, trackingNormal: true)
        }
        #expect(engine.assess(input(.chair), needs: .unspecified).state == .potentialBarrier)
        #expect(engine.assess(input(.door), needs: .unspecified).state == .outsideEstimatedPath)
        #expect(engine.assess(input(.person), needs: .unspecified).state == .outsideEstimatedPath)
    }

    @Test func unclearItemsAreDrawnOnlyWhenTheyCouldBeAhead() {
        #expect(LiveVisionPipeline.couldBeAhead(UprightRect(x0: 0.4, y0: 0.5, x1: 0.6, y1: 0.8)))
        #expect(!LiveVisionPipeline.couldBeAhead(UprightRect(x0: 0.4, y0: 0.0, x1: 0.6, y1: 0.3))) // high up / far
        #expect(!LiveVisionPipeline.couldBeAhead(UprightRect(x0: 0.85, y0: 0.5, x1: 1.0, y1: 0.9))) // far side
    }
}
