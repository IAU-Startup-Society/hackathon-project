import CoreGraphics
import Foundation
import simd
@testable import SpatialKit
import Testing

// AccessLens 3.0 path-first logic (docs/path-first/08 §1): ground class grid, image-space passage, ground grid,
// passage planner, ground overlay projection. Synthetic, deterministic scenes only — no model output is faked.

private let labels = ["--", "person", "chair", "floor (other)", "wall (other)", "stairs", "door"]
private let FLOOR: UInt16 = 3, WALL: UInt16 = 4, CHAIR: UInt16 = 2, STAIRS: UInt16 = 5, DOOR: UInt16 = 6
private let labelMap = SegmentationLabelMap(labels: labels)

/// Floor below `horizon`, wall above, then rectangles `(class, x0, y0, x1, y1)` inclusive, on a w×h map.
private func scene(w: Int = 60, h: Int = 80, horizon: Int = 30, rects: [(UInt16, Int, Int, Int, Int)] = []) -> GroundClassGrid {
    var c = [UInt16](repeating: FLOOR, count: w * h)
    for y in 0..<horizon { for x in 0..<w { c[y * w + x] = WALL } }
    for (cls, x0, y0, x1, y1) in rects { for y in y0...y1 { for x in x0...x1 { c[y * w + x] = cls } } }
    return GroundClassGrid(map: SegmentationMap(width: w, height: h, classes: c), labelMap: labelMap, targetCols: w)
}

@Suite("Path first — image-space passage")
struct ImagePassageTests {
    @Test func floorBeyondAWallIsNotConnectedEvidence() {
        // A floor patch at the top, separated from the near floor by a wall band.
        let g = scene(rects: [(WALL, 0, 40, 59, 44), (FLOOR, 0, 0, 59, 10)])
        #expect(g.isConnectedFloor(30, 79))
        #expect(!g.isConnectedFloor(30, 5))
    }

    @Test func emptyFloorGivesAPassageThatStopsWhereFloorIsNotSeen() throws {
        guard case .passage(let p) = ImagePassageAnalyzer().analyze(scene()) else { Issue.record("expected passage"); return }
        #expect(p.end == .notObservedFurther)
        #expect(p.topY <= 0.4)
        #expect(p.extent > 0.5)
    }

    @Test func chairStraightAheadEndsThePassageAsAnObstacle() {
        guard case .passage(let p) = ImagePassageAnalyzer().analyze(scene(rects: [(CHAIR, 15, 40, 45, 55)])) else {
            Issue.record("expected passage"); return
        }
        #expect(p.end == .obstacle)
        #expect(p.topY >= 55.0 / 80 && p.topY <= 0.75)
    }

    @Test func chairsAtTheSidesDoNotEndThePassage() {
        let g = scene(rects: [(CHAIR, 0, 45, 10, 60), (CHAIR, 50, 45, 59, 60)])
        guard case .passage(let p) = ImagePassageAnalyzer().analyze(g) else { Issue.record("expected passage"); return }
        #expect(p.end == .notObservedFurther)
        #expect(p.topY < 45.0 / 80)
    }

    @Test func aDoorwayNextToTheRunStopsThePassage() {
        // Door frame on both sides of the floor band (glass between is labelled floor by the model).
        let g = scene(rects: [(DOOR, 18, 20, 24, 50), (DOOR, 36, 20, 42, 50)])
        guard case .passage(let p) = ImagePassageAnalyzer().analyze(g) else { Issue.record("expected passage"); return }
        #expect(p.end == .doorway)
        #expect(p.topY >= 50.0 / 80)
    }

    @Test func stairsAheadAreALevelChange() {
        guard case .passage(let p) = ImagePassageAnalyzer().analyze(scene(rects: [(STAIRS, 0, 30, 59, 50)])) else {
            Issue.record("expected passage"); return
        }
        #expect(p.end == .levelChange)
    }

    @Test func noFloorIsInsufficient() {
        #expect(ImagePassageAnalyzer().analyze(scene(horizon: 80)) == .insufficientFloor)
    }
}

// MARK: - Metric grid + planner

/// Camera at the origin, 1.4 m above the floor (floor y = −1.4), looking along −z (forward = −z, right = +x).
private let camera = matrix_identity_float4x4
private let floorY: Float = -1.4

/// Ground grid from areas in the heading frame (forward metres ahead, lateral metres right): `.` floor, `#` occupied,
/// `S` stairs, `D` doorway. Everything else stays unknown.
typealias Area = (sym: String, forward: ClosedRange<Double>, lateral: ClosedRange<Double>)
private func grid(_ areas: [Area]) -> GroundGrid {
    var obs: [GroundObservation] = []
    for area in areas {
        let sym = area.sym
        let state: GroundCellState = switch sym {
        case ".": .observedFloor
        case "#": .occupied
        case "S": .levelChange
        case "D": .doorway
        default: .unknown
        }
        var f = area.forward.lowerBound
        while f <= area.forward.upperBound + 1e-6 {
            var l = area.lateral.lowerBound
            while l <= area.lateral.upperBound + 1e-6 {
                obs.append(GroundObservation(x: Float(l), z: Float(-f), state: state))
                l += 0.05
            }
            f += 0.05
        }
    }
    var g = GroundGrid()
    // Floor first, then blocking evidence (same frame: blocking wins).
    g.integrate(obs.filter { $0.state == .observedFloor } + obs.filter { $0.state != .observedFloor }, floor: FloorPlane(y: floorY, support: .horizontalPlane), now: 10, camera: .zero)
    return g
}

private func plan(_ g: GroundGrid, width: Double = 0.9) -> PassageAssessment {
    PassagePlanner().plan(grid: g, cameraTransform: camera, now: 10, analysisWidthM: width)
}

@Suite("Path first — passage planner")
struct PassagePlannerTests {
    let corridor: [Area] = [(".", 1.0...5.0, -1.0...1.0)]

    @Test func openCorridorGivesACandidateThatStopsWhereFloorIsNotObserved() {
        guard case .candidate(let p) = plan(grid(corridor)) else { Issue.record("expected candidate"); return }
        #expect(p.startForwardM >= 0.9 && p.startForwardM <= 1.3)
        #expect(p.endForwardM >= 4.6 && p.endForwardM <= 5.1)
        #expect(p.end == .notObservedFurther)
        // Never beyond the observed floor, never outside the corridor.
        for pt in p.points { #expect(-pt.z <= 5.1 && abs(pt.x) <= 1.0); #expect(pt.y == floorY) }
        #expect(p.narrowestEstimateM <= 2.2)
    }

    @Test func chairAcrossTheCorridorStopsThePassageBeforeIt() {
        let a = plan(grid(corridor + [("#", 3.0...3.3, -1.0...1.0)]))
        guard let p = a.passage else { Issue.record("expected a passage"); return }
        #expect(p.end == .obstacle)
        #expect(p.endForwardM < 3.0 - 0.45)
    }

    @Test func chairAtTheSideOutsideTheInflatedCorridorDoesNotStopIt() {
        let g = grid([(".", 1.0...5.0, -1.5...1.5), ("#", 2.5...2.9, 1.1...1.5)])
        guard case .candidate(let p) = plan(g) else { Issue.record("expected candidate"); return }
        #expect(p.endForwardM >= 4.5)
    }

    @Test func gapNarrowerThanTheAnalysisWidthIsNotPassed() {
        // Two chairs leave a 0.5 m gap at 3 m; the corridor is otherwise 2 m wide.
        let g = grid(corridor + [("#", 3.0...3.3, -1.0...(-0.25)), ("#", 3.0...3.3, 0.25...1.0)])
        guard let p = plan(g, width: 0.9).passage else { Issue.record("expected a passage"); return }
        #expect(p.endForwardM < 3.0)
        #expect(p.end == .obstacle)
    }

    @Test func narrowerProfileWidthPassesTheSameGap() {
        // A 1.0 m gap between two blocks at 3 m: 0.6 m (+2×0.1 margin) passes, 1.2 m does not.
        let g = grid(corridor + [("#", 3.0...3.3, -1.0...(-0.5)), ("#", 3.0...3.3, 0.5...1.0)])
        guard let narrow = plan(g, width: 0.6).passage, let wide = plan(g, width: 1.2).passage else {
            Issue.record("expected passages"); return
        }
        #expect(narrow.endForwardM > 3.5)
        #expect(wide.endForwardM < 3.0)
    }

    @Test func unknownBandIsNeverCrossed() {
        // Floor again beyond an unobserved band (2.6–3.0 m).
        let g = grid([(".", 1.0...2.5, -1.0...1.0), (".", 3.1...5.0, -1.0...1.0)])
        guard case .candidate(let p) = plan(g) else { Issue.record("expected candidate"); return }
        #expect(p.endForwardM <= 2.6)
        #expect(p.end == .notObservedFurther)
    }

    @Test func stairsAheadAreReportedAsALevelChange() {
        let a = plan(grid(corridor + [("S", 2.5...2.8, -1.0...1.0)]))
        #expect(a.passage?.end == .levelChange)
    }

    @Test func noFloorNearbyIsNoObservedStart() {
        #expect(plan(grid([(".", 4.0...5.0, -1.0...1.0)])) == .noObservedStart)
    }

    @Test func blockedRightAwayIsBlockedNotACandidateBeyondIt() {
        guard case .blocked(let end, let at, _) = plan(grid(corridor + [("#", 1.4...1.7, -1.0...1.0)])) else {
            Issue.record("expected blocked"); return
        }
        #expect(end == .obstacle)
        #expect(at < 1.8)
    }

    @Test func passageBendsAroundAnObstacleOnlyThroughObservedFloor() {
        // Wide observed floor; a block straight ahead at 3 m leaves the right side open.
        let g = grid([(".", 1.0...5.0, -2.0...2.0), ("#", 3.0...3.4, -2.0...0.3)])
        guard case .candidate(let p) = plan(g) else { Issue.record("expected candidate"); return }
        #expect(p.endForwardM > 3.5)
        #expect(p.bend == .right)
        // Every point keeps the inflated clearance from the block.
        for pt in p.points where -pt.z >= 2.9 && -pt.z <= 3.5 { #expect(pt.x >= 0.3 + 0.45) }
    }

    @Test func distanceTransformCountsBordersAsBlocked() {
        let d = PassagePlanner.distanceTransform(nf: 5, nl: 5) { $0 == 12 }
        #expect(d[12] == 0)
        #expect(d[0] <= 1)
        #expect(d[6] <= 1.5)
    }
}

@Suite("Path first — ground grid")
struct GroundGridTests {
    let plane = FloorPlane(y: floorY, support: .horizontalPlane)

    @Test func oneFloorFrameDoesNotEraseAnObstacle() {
        var g = GroundGrid()
        g.integrate([GroundObservation(x: 0, z: -2, state: .occupied)], floor: plane, now: 1, camera: .zero)
        g.integrate([GroundObservation(x: 0, z: -2, state: .observedFloor)], floor: plane, now: 1.1, camera: .zero)
        #expect(g.state(x: 0, z: -2, now: 1.1) == .occupied)
        g.integrate([GroundObservation(x: 0, z: -2, state: .observedFloor)], floor: plane, now: 1.2, camera: .zero)
        #expect(g.state(x: 0, z: -2, now: 1.2) == .observedFloor)
    }

    @Test func evidenceExpiresToUnknownNotToFree() {
        var g = GroundGrid()
        g.integrate([GroundObservation(x: 0, z: -2, state: .occupied), GroundObservation(x: 1, z: -2, state: .observedFloor)], floor: plane, now: 1, camera: .zero)
        #expect(g.state(x: 0, z: -2, now: 1 + g.blockedTTL + 0.1) == .unknown)
        #expect(g.state(x: 1, z: -2, now: 1 + g.floorTTL + 0.1) == .unknown)
    }

    @Test func aDifferentFloorHeightClearsTheGrid() {
        var g = GroundGrid()
        g.integrate([GroundObservation(x: 0, z: -2, state: .observedFloor)], floor: plane, now: 1, camera: .zero)
        g.integrate([], floor: FloorPlane(y: floorY - 0.5, support: .horizontalPlane), now: 2, camera: .zero)
        #expect(g.state(x: 0, z: -2, now: 2) == .unknown)
    }

    @Test func sameFrameBlockingWinsOverFloor() {
        var g = GroundGrid()
        g.integrate([GroundObservation(x: 0, z: -2, state: .occupied), GroundObservation(x: 0.01, z: -2.01, state: .observedFloor)], floor: plane, now: 1, camera: .zero)
        #expect(g.state(x: 0, z: -2, now: 1) == .occupied)
    }
}

@Suite("Path first — projection")
struct GroundProjectionTests {
    /// Portrait frame, camera 1.4 m above the floor, pitched 30° down.
    /// Portrait frame, camera 1.4 m above the floor, pitched 30° down. ARKit camera space stays landscape: in
    /// portrait, image-down is camera +x and image-right is camera +y.
    func pitchedFrame() -> LiveFrameContext {
        let portrait = simd_float3x3(columns: (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)))
        let r = simd_float3x3(simd_quatf(angle: -.pi / 6, axis: SIMD3(1, 0, 0))) * portrait
        let t = simd_float4x4(columns: (SIMD4(r.columns.0, 0), SIMD4(r.columns.1, 0), SIMD4(r.columns.2, 0), SIMD4(0, 1.4, 0, 1)))
        return LiveFrameContext(
            sessionID: UUID(), timestamp: 0, orientation: .right, sensorSize: PixelSize(width: 1920, height: 1440),
            intrinsics: CameraIntrinsics(fx: 1400, fy: 1400, cx: 960, cy: 720), cameraTransform: t, trackingState: .normal, hasSceneDepth: false
        )
    }

    @Test func imageCentreLandsWhereThePitchSaysAndLowerRowsAreNearer() {
        let f = pitchedFrame()
        let geo = KeyframeGeometry(cameraTransform: f.cameraTransform, intrinsics: f.intrinsics, imageTransform: f.imageTransform)
        func hit(_ p: UprightPoint) -> SIMD3<Float> {
            let r = geo.worldRay(normalizedUpright: p)
            return r.point(at: (0 - r.origin.y) / r.direction.y)
        }
        let centre = hit(UprightPoint(0.5, 0.5)), bottom = hit(UprightPoint(0.5, 0.95)), right = hit(UprightPoint(0.9, 0.5))
        #expect(abs(-centre.z - 1.4 / tan(Float.pi / 6)) < 0.05)
        #expect(-bottom.z < -centre.z)
        #expect(right.x > 0.3) // image right is world right
    }

    @Test func projectorKeepsOnlyNearFloorAndContactLines() {
        let f = pitchedFrame()
        // Floor in the lower half, a chair in the middle of it.
        var c = [UInt16](repeating: FLOOR, count: 40 * 40)
        for y in 0..<18 { for x in 0..<40 { c[y * 40 + x] = WALL } }
        for y in 24...30 { for x in 15...25 { c[y * 40 + x] = CHAIR } }
        let g = GroundClassGrid(map: SegmentationMap(width: 40, height: 40, classes: c), labelMap: labelMap, targetCols: 40)
        let obs = GroundProjector().observations(grid: g, frame: f, floor: FloorPlane(y: 0, support: .horizontalPlane))
        #expect(obs.contains { $0.state == .observedFloor })
        let occupied = obs.filter { $0.state == .occupied }
        #expect(!occupied.isEmpty)
        // The chair's contact line is in front of the camera, within range.
        #expect(occupied.allSatisfy { $0.z < 0 && sqrt($0.x * $0.x + $0.z * $0.z) <= 6.01 })
    }

    @Test func overlayClipsPointsBehindTheCamera() {
        let proj = GroundOverlayProjection(
            cameraTransform: matrix_identity_float4x4, intrinsics: CameraIntrinsics(fx: 1400, fy: 1400, cx: 960, cy: 720),
            sensorSize: PixelSize(width: 1920, height: 1440), displayTransform: .identity, viewSize: CGSize(width: 1920, height: 1440)
        )
        #expect(proj.project(SIMD3(0, -1, 1)) == nil)
        let ahead = proj.project(SIMD3(0, 0, -2))!
        #expect(abs(ahead.x - 960) < 0.5 && abs(ahead.y - 720) < 0.5)
        let pieces = proj.projectPolyline([SIMD3(0, -1, 1), SIMD3(0, -1, -1), SIMD3(0, -1, -3)])
        #expect(pieces.count == 1)
        #expect(pieces[0].count == 3) // clipped start + two visible points
    }
}

@Suite("Path first — instance audit fixes")
struct InstanceAuditTests {
    let ex = InstanceExtractor(labelMap: labelMap)

    @Test func neighbouringChairsAtDifferentDepthsStaySeparate() {
        // Two chairs 1.5 % apart; the right one stands further back (its floor line is higher).
        var c = [UInt16](repeating: FLOOR, count: 100 * 100)
        for y in 50...85 { for x in 20...40 { c[y * 100 + x] = CHAIR } }
        for y in 40...70 { for x in 42...62 { c[y * 100 + x] = CHAIR } }
        #expect(ex.extract(SegmentationMap(width: 100, height: 100, classes: c)).count == 2)
    }

    @Test func touchingChairsMergedByTheModelAreFlaggedAsAPossibleGroup() {
        // One semantic region: two seats joined at the top, two separate bases on the floor.
        var c = [UInt16](repeating: FLOOR, count: 100 * 100)
        for y in 40...60 { for x in 15...85 { c[y * 100 + x] = CHAIR } }
        for y in 61...80 { for x in 17...30 { c[y * 100 + x] = CHAIR } }
        for y in 61...80 { for x in 70...83 { c[y * 100 + x] = CHAIR } }
        let inst = ex.extract(SegmentationMap(width: 100, height: 100, classes: c))
        #expect(inst.count == 1)
        #expect(inst.first?.mayBeGroup == true)
    }

    @Test func oneChairWithLegsIsNotAGroup() {
        var c = [UInt16](repeating: FLOOR, count: 100 * 100)
        for y in 40...60 { for x in 30...50 { c[y * 100 + x] = CHAIR } }
        for y in 61...75 { for x in [30, 31, 49, 50] { c[y * 100 + x] = CHAIR } } // legs ~18 % of the seat apart
        let inst = ex.extract(SegmentationMap(width: 100, height: 100, classes: c))
        #expect(inst.count == 1)
        // Two leg runs, but a single chair is not much wider than tall: not flagged.
        #expect(inst.first?.mayBeGroup == false)
    }
}

@Suite("Path first — relevance")
struct PassageRelevanceTests {
    func passage(end: PassageEnd) -> CandidatePassage {
        CandidatePassage(
            points: [SIMD3(0, -1.4, -1), SIMD3(0, -1.4, -2), SIMD3(0, -1.4, -3)], halfWidths: [0.45, 0.45, 0.45],
            startForwardM: 1, endForwardM: 3, end: end, endPoint: SIMD3(0, -1.4, -3.2), narrowestEstimateM: 1.2, bend: .none,
            support: .horizontalPlane
        )
    }

    @Test func objectBesideThePassageIsQuiet() {
        let r = PassageRelevance.relation(groundPoints: [SIMD3(1.3, -1.4, -2), SIMD3(1.7, -1.4, -2)], passage: passage(end: .notObservedFurther), halfNeed: 0.55)
        #expect(r == .outside)
    }

    @Test func objectThatEndsThePassageIsRelevantEvenOffCentre() {
        let r = PassageRelevance.relation(groundPoints: [SIMD3(0.8, -1.4, -3.3), SIMD3(1.0, -1.4, -3.3)], passage: passage(end: .obstacle), halfNeed: 0.55)
        #expect(r == .endsPassage)
    }

    @Test func sameObjectIsQuietWhenThePassageEndsForAnotherReason() {
        let r = PassageRelevance.relation(groundPoints: [SIMD3(1.0, -1.4, -3.3), SIMD3(1.4, -1.4, -3.3)], passage: passage(end: .notObservedFurther), halfNeed: 0.55)
        #expect(r == .outside)
    }

    @Test func floorPlanePrefersClassifiedFloorAndIgnoresTables() {
        let planes = [PlaneCandidate(y: 0.75, area: 1.2, classifiedFloor: false), PlaneCandidate(y: 0, area: 4, classifiedFloor: true)]
        #expect(FloorPlaneEstimator.select(planes, cameraY: 1.4) == FloorPlane(y: 0, support: .classifiedFloorPlane))
        let unclassified = [PlaneCandidate(y: 0.75, area: 1.2, classifiedFloor: false), PlaneCandidate(y: 0.02, area: 2, classifiedFloor: false)]
        #expect(FloorPlaneEstimator.select(unclassified, cameraY: 1.4) == FloorPlane(y: 0.02, support: .horizontalPlane))
        // A desk 0.3 m under a seated person's phone is not the floor.
        #expect(FloorPlaneEstimator.select([PlaneCandidate(y: 0.6, area: 1, classifiedFloor: false)], cameraY: 0.9) == nil)
    }

    @Test func passageRelationReplacesTheHeadingBand() {
        // An object at the edge of the old heading band (would be amber) is quiet when the passage says outside.
        let input = TraversabilityInput(
            objectClass: .chair, ground: GroundRelation(forwardM: 2, lateralMinM: 0.5, lateralMaxM: 0.8, quality: .measuredPlane),
            footprint: nil, floorContact: 1, semantic: nil, confirmed: true, trackingNormal: true, passageRelation: .outside
        )
        #expect(TraversabilityEngine().assess(input, needs: .unspecified).state == .outsideEstimatedPath)
        var ends = input
        ends.passageRelation = .endsPassage
        #expect(TraversabilityEngine().assess(ends, needs: .unspecified).state == .observedObstruction)
    }
}
