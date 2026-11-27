import ARKit
import CoreGraphics
import CoreML
import Foundation
import Observation
import RealityKit
import UIKit

/// Visual style of an overlay item — derived from the assessment, never from colour alone (the UI adds text/icons).
public enum OverlayStyle: String, Sendable, Hashable {
    /// Observed obstruction in the estimated path: red mask + solid outline.
    case obstruction
    /// Potential barrier: amber mask + dashed outline.
    case potential
    /// Positive feature: green outline only.
    case positive
    /// Unknown relation: neutral dashed outline.
    case unknown
    /// Outside the path: not drawn (diagnostic mode: thin grey outline).
    case neutral

    public init(_ state: AssessmentState) {
        switch state {
        case .observedObstruction: self = .obstruction
        case .potentialBarrier: self = .potential
        case .positiveFeature: self = .positive
        case .unknown: self = .unknown
        case .outsideEstimatedPath: self = .neutral
        }
    }
}

/// One drawable object for the current display frame.
public struct LiveRenderItem: Sendable, Identifiable {
    public let id: Int
    public let track: LiveTrack
    public let style: OverlayStyle
    /// Contours in map pixels (of `track.instance.mask`), computed once per inference.
    public let contours: [[SIMD2<Double>]]

    public init(id: Int, track: LiveTrack, style: OverlayStyle, contours: [[SIMD2<Double>]]) {
        self.id = id
        self.track = track
        self.style = style
        self.contours = contours
    }
}

/// What the overlay needs every display frame (≈60 Hz). Masks change only when `generation` changes.
public struct LiveRenderFrame: Sendable {
    public var generation: Int
    public var viewSize: CGSize
    /// Upright-normalised → current view, for the mask frame (rotation compensated).
    public var projection: OverlayProjection
    public var mapSize: PixelSize
    public var items: [LiveRenderItem]
    /// Objects missed in the latest inference: drawn once more as a faint outline (fade-out), with their own projection.
    public var fading: [(LiveRenderItem, OverlayProjection)] = []
    /// Approximate cloud-only boxes (dashed, labelled) with their own projection.
    public var approximate: [(CloudOnlyObservation, OverlayProjection)]
    /// Path first: the observed candidate passage (world space) and the projection of the floor into the current view.
    public var passage: PassageAssessment = .unavailable
    public var ground: GroundOverlayProjection?
    /// Developer view: object outlines, masks and cloud boxes are drawn too.
    public var diagnostic = false
}

/// Measured pipeline numbers (shown in the diagnostics panel and written by the metrics recorder). These are
/// measurements of the running app, never targets.
public struct LiveStats: Sendable, Equatable {
    public var inferenceMs: Double = 0
    public var totalMs: Double = 0
    public var inferencePerSecond: Double = 0
    public var framesAnalysed = 0
    public var thermal: ProcessInfo.ThermalState = .nominal
    public var modelName: String = "—"
    public var computeUnits: String = "all"
    /// AR camera frame rate (the overlay is updated on every AR frame).
    public var cameraFPS: Double = 0
    public var lateCameraFrames = 0
    /// Current pacing interval of local inference (s).
    public var inferenceInterval: TimeInterval = 1.0 / 12
    /// Capture → result applied on the main thread (ms), recent window.
    public var endToEndMsP50: Double = 0
    public var endToEndMsP90: Double = 0
    public var inferenceMsP90: Double = 0
    /// New track ids created since start (tracking churn) and displayed state changes (flicker).
    public var tracksCreated = 0
    public var stateChanges = 0
    /// Visible tracks by floor geometry quality in the latest inference.
    public var groundMeasured = 0
    public var groundEstimated = 0
    public var groundImageOnly = 0
    public var groundNone = 0
}

/// Result of the on-device compute-unit benchmark (docs/live-2/05).
public struct ComputeUnitBenchmark: Sendable, Equatable, Identifiable {
    public var units: String
    public var loadMs: Double
    public var medianMs: Double
    public var p90Ms: Double
    public var runs: Int
    public var error: String?
    public var id: String { units }
}

/// The live Lens pipeline (docs/live-2/02-architecture.md): ARKit frame → scheduler (latest frame wins, one inference in
/// flight, adaptive pacing) → on-device segmentation → instances → tracking → floor raycasts → traversability with
/// hysteresis → render state. Main actor; inference runs on `SegmentationEngine`'s own queue. Reuses the AR session's
/// `capturedImage` (no second camera session).
@MainActor
@Observable
public final class LiveVisionPipeline {
    public enum LocalStatus: Equatable, Sendable {
        case idle
        case starting
        case running
        case paused
        /// Thermal state critical: local inference stopped until the phone cools down.
        case throttled
        /// The on-device model is not bundled (run scripts/fetch-live-models.sh before building).
        case modelMissing
        case modelFailed(String)
        /// No world tracking (Simulator, unsupported device).
        case arUnavailable

        public var isModelFailure: Bool { if case .modelFailed = self { true } else { false } }
    }

    public private(set) var status: LocalStatus = .idle
    /// Assessed, drawable tracks of the latest inference (observation-driven UI: summary, accessibility).
    public private(set) var items: [LiveRenderItem] = []
    public private(set) var cloudOnly: [CloudOnlyObservation] = []
    /// Path first (docs/path-first/04, 05): the locally observed candidate passage, updated at inference rate.
    public private(set) var passage: PassageAssessment = .unavailable
    /// How the floor used for the passage was found (nil = image only).
    public private(set) var floorSupport: FloorSupport?
    /// Updated about once per second (not per frame) to keep SwiftUI work low.
    public private(set) var stats = LiveStats()
    public private(set) var trackingState: TrackingStateCode = .notAvailable
    public private(set) var benchmarkResults: [ComputeUnitBenchmark] = []
    public private(set) var isBenchmarking = false
    /// The person's needs; changing them re-assesses immediately (no hysteresis delay).
    public var needs: MobilityNeeds = .unspecified {
        didSet { if needs != oldValue { reassess(immediate: true) } }
    }
    /// Show objects outside the path as neutral outlines.
    public var diagnosticMode = false {
        didSet { if diagnosticMode != oldValue { reassess(immediate: false) } }
    }

    /// Called on every AR frame with the render state (UIKit overlay; not observed by SwiftUI).
    @ObservationIgnored public var renderTick: (@MainActor (LiveRenderFrame) -> Void)?

    @ObservationIgnored public let controller: ARSessionController
    @ObservationIgnored private var engine: SegmentationEngine?
    @ObservationIgnored private var tracker = ObjectTracker()
    @ObservationIgnored private let traversal = TraversabilityEngine()
    @ObservationIgnored private var inFlight = false
    @ObservationIgnored private var lastInferenceStart: TimeInterval = 0
    @ObservationIgnored private var lastAnalysed: (frame: LiveFrameContext, buffer: CVPixelBuffer)?
    @ObservationIgnored private var lastMapSize = PixelSize(width: 1, height: 1)
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var currentCamera: simd_float4x4 = matrix_identity_float4x4
    @ObservationIgnored private var currentDisplay: CGAffineTransform = .identity
    @ObservationIgnored private var viewSize: CGSize = .zero
    @ObservationIgnored private var rateWindow: [TimeInterval] = []
    @ObservationIgnored private var snapshots: [UUID: CloudFrameSnapshot] = [:]
    @ObservationIgnored private let encoder = UprightJPEGEncoder()
    @ObservationIgnored private var rate = AdaptiveInferenceRate()
    @ObservationIgnored private var meter = FrameRateMeter()
    @ObservationIgnored private var lastStatsPublish: TimeInterval = 0
    @ObservationIgnored private var e2eWindow: [Double] = []
    @ObservationIgnored private var inferenceWindow: [Double] = []
    @ObservationIgnored private var lastTrackID = 0
    @ObservationIgnored private var shownIDs: Set<Int> = []
    @ObservationIgnored private var fading: [LiveRenderItem] = []
    @ObservationIgnored private var pending = LiveStats()
    // Path first.
    @ObservationIgnored private var groundGrid = GroundGrid()
    @ObservationIgnored private var gridSession: UUID?
    @ObservationIgnored private let planner = PassagePlanner()
    @ObservationIgnored private let projector = GroundProjector()
    @ObservationIgnored private let imageAnalyzer = ImagePassageAnalyzer()
    @ObservationIgnored private var imagePassage: (ImagePassage, LiveFrameContext)?
    @ObservationIgnored private var floorY: Float?
    @ObservationIgnored private var currentIntrinsics = CameraIntrinsics(fx: 1, fy: 1, cx: 0, cy: 0)
    @ObservationIgnored private var currentSensorSize = PixelSize(width: 1, height: 1)
    /// A different kind of passage result must repeat once before it replaces the shown one — except a blockage,
    /// which is shown at once (invalidation beats visual stability).
    @ObservationIgnored private var pendingPassageKind: Int?

    /// Fastest local inference pacing (≈12 Hz). A target, not a measurement; `AdaptiveInferenceRate` slows it down.
    @ObservationIgnored public var minInferenceInterval: TimeInterval = 1.0 / 12 {
        didSet { rate.minInterval = minInferenceInterval }
    }

    public init(controller: ARSessionController, engine: SegmentationEngine?) {
        self.controller = controller
        self.engine = engine
        if let engine { stats.modelName = engine.adapter.descriptor.name }
    }

    // MARK: Model

    /// Compute units chosen in the diagnostics panel (persisted per device); default `.all`.
    public static let computeUnitsKey = "al.live.computeUnits"
    public static let computeUnitChoices: [(name: String, units: MLComputeUnits)] = [
        ("all", .all), ("cpuAndNeuralEngine", .cpuAndNeuralEngine), ("cpuAndGPU", .cpuAndGPU), ("cpuOnly", .cpuOnly),
    ]

    static func units(named name: String?) -> (String, MLComputeUnits) {
        computeUnitChoices.first { $0.name == name }.map { ($0.name, $0.units) } ?? ("all", .all)
    }

    /// Loads the bundled model (or reports it missing). `computeUnits` defaults to the persisted choice.
    public static func makeEngine(bundle: Bundle = .main, computeUnits: String? = nil) -> Result<SegmentationEngine, SegmentationError> {
        guard let url = CoreMLSemanticSegmenter.bundledModelURL(in: bundle) else { return .failure(.modelMissing) }
        let (_, units) = Self.units(named: computeUnits ?? UserDefaults.standard.string(forKey: computeUnitsKey))
        do {
            return .success(SegmentationEngine(adapter: try CoreMLSemanticSegmenter(modelURL: url, computeUnits: units)))
        } catch let e as SegmentationError {
            return .failure(e)
        } catch {
            return .failure(.modelLoadFailed(String(describing: error)))
        }
    }

    public var hasLocalModel: Bool { engine != nil }

    /// Switches compute units (diagnostics). Reloads the model; tracks restart.
    public func setComputeUnits(_ name: String) {
        UserDefaults.standard.set(name, forKey: Self.computeUnitsKey)
        guard engine != nil else { return }
        if case .success(let e) = Self.makeEngine(computeUnits: name) {
            engine = e
            stats.computeUnits = name
            reset()
        }
    }

    /// Measures model latency for each compute-unit setting on the latest camera frame (live inference pauses
    /// meanwhile). Results are device measurements; the first run per setting includes load/compile (`loadMs`).
    public func runBenchmark(iterations: Int = 15) async {
        guard !isBenchmarking, let url = CoreMLSemanticSegmenter.bundledModelURL(), let (frame, buffer) = lastAnalysed else { return }
        isBenchmarking = true
        defer { isBenchmarking = false }
        let box = UncheckedBuffer(buffer: buffer)
        var results: [ComputeUnitBenchmark] = []
        for choice in Self.computeUnitChoices {
            let r: ComputeUnitBenchmark = await Task.detached(priority: .userInitiated) {
                let t0 = CFAbsoluteTimeGetCurrent()
                guard let model = try? CoreMLSemanticSegmenter(modelURL: url, computeUnits: choice.units) else {
                    return ComputeUnitBenchmark(units: choice.name, loadMs: 0, medianMs: 0, p90Ms: 0, runs: 0, error: "load failed")
                }
                var times: [Double] = []
                var load = 0.0
                for i in 0...iterations {
                    let s = CFAbsoluteTimeGetCurrent()
                    _ = try? model.segment(box.buffer, orientation: frame.orientation.cgImagePropertyOrientation)
                    let ms = (CFAbsoluteTimeGetCurrent() - s) * 1000
                    if i == 0 { load = (CFAbsoluteTimeGetCurrent() - t0) * 1000 } else { times.append(ms) }
                }
                return ComputeUnitBenchmark(
                    units: choice.name, loadMs: load, medianMs: Percentile.of(times, 0.5) ?? 0, p90Ms: Percentile.of(times, 0.9) ?? 0,
                    runs: times.count, error: nil
                )
            }.value
            results.append(r)
            benchmarkResults = results
        }
    }

    // MARK: Lifecycle

    /// Starts consuming AR frames (the AR session itself is started by the Lens).
    public func start(engineResult: Result<SegmentationEngine, SegmentationError>?) {
        if let engineResult {
            switch engineResult {
            case .success(let e):
                engine = e
                stats.modelName = e.adapter.descriptor.name
                stats.computeUnits = Self.units(named: UserDefaults.standard.string(forKey: Self.computeUnitsKey)).0
            case .failure(let err): engine = nil; status = err == .modelMissing ? .modelMissing : .modelFailed(String(describing: err))
            }
        }
        guard controller.tier.supportsWorldTracking else { status = .arUnavailable; return }
        controller.frameObserver = { [weak self] frame in self?.handle(frame) }
        if engine != nil { status = .starting }
        reset()
    }

    public func pause() {
        guard status != .arUnavailable else { return }
        if engine != nil { status = .paused }
        resetPassage()
        tracker.reset()
        items = []
        fading = []
        shownIDs = []
        cloudOnly = []
        publishEmpty()
    }

    public func resume() {
        guard controller.tier.supportsWorldTracking else { status = .arUnavailable; return }
        if engine != nil { status = .starting }
    }

    /// Leaving Lens: stop consuming frames, drop everything (late inference results are discarded by session id).
    public func stop() {
        controller.frameObserver = nil
        if status != .arUnavailable && status != .modelMissing { status = .idle }
        reset()
        publishEmpty()
    }

    private func reset() {
        resetPassage()
        tracker.reset()
        items = []
        fading = []
        shownIDs = []
        cloudOnly = []
        snapshots = [:]
        lastAnalysed = nil
        inFlight = false
        rate = AdaptiveInferenceRate()
        rate.minInterval = minInferenceInterval
    }

    private func resetPassage() {
        groundGrid.reset()
        gridSession = nil
        imagePassage = nil
        floorY = nil
        pendingPassageKind = nil
        if passage != .unavailable { passage = .unavailable }
        if floorSupport != nil { floorSupport = nil }
    }

    private func publishEmpty() {
        generation += 1
        renderTick?(LiveRenderFrame(generation: generation, viewSize: viewSize, projection: .identity, mapSize: lastMapSize, items: [], approximate: []))
    }

    public var isPaused: Bool { status == .paused }

    // MARK: Frames

    private func handle(_ frame: ARFrame) {
        let tracking = TrackingStateCode(frame.camera.trackingState)
        if tracking != trackingState { trackingState = tracking }
        currentCamera = frame.camera.transform
        currentIntrinsics = CameraIntrinsics(frame.camera.intrinsics)
        currentSensorSize = PixelSize(width: Int(frame.camera.imageResolution.width), height: Int(frame.camera.imageResolution.height))
        viewSize = controller.arView.bounds.size
        let interface = controller.arView.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
        currentDisplay = frame.displayTransform(for: interface, viewportSize: viewSize)

        let now = frame.timestamp
        meter.add(now)
        let thermal = ProcessInfo.processInfo.thermalState
        if now - lastStatsPublish >= 1 { publishStats(now: now, thermal: thermal) }
        if thermal == .critical {
            if status == .running || status == .starting { status = .throttled }
        } else if status == .throttled {
            status = .running
        }

        if engine == nil, status == .modelMissing || status.isModelFailure, now - lastInferenceStart >= 1,
           let copy = PixelBufferCopy.deepCopy(frame.capturedImage) {
            // Degraded cloud-only mode: keep one recent frame per second for cloud hints (no local masks).
            lastAnalysed = (makeContext(frame, tracking: tracking), copy)
            lastInferenceStart = now
        }
        if let engine, !inFlight, !isBenchmarking, status == .running || status == .starting,
           now - lastInferenceStart >= rate.interval, viewSize.width > 0,
           let copy = PixelBufferCopy.deepCopy(frame.capturedImage) {
            let ctx = makeContext(frame, tracking: tracking)
            inFlight = true
            lastInferenceStart = now
            let epoch = controller.epoch
            let box = UncheckedBuffer(buffer: copy)
            Task { @MainActor [weak self] in
                do {
                    let result = try await engine.run(box, frame: ctx)
                    self?.didInfer(result, buffer: box.buffer, epoch: epoch)
                } catch {
                    self?.inFlight = false
                    if case let e as SegmentationError = error { self?.status = .modelFailed(String(describing: e)) }
                }
            }
        }
        emitRenderFrame()
    }

    private func publishStats(now: TimeInterval, thermal: ProcessInfo.ThermalState) {
        lastStatsPublish = now
        let heat: AdaptiveInferenceRate.Heat = switch thermal {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        default: .critical
        }
        rate.update(cameraFPS: meter.fps, inferenceMs: stats.totalMs, heat: heat)
        var s = stats
        s.thermal = thermal
        s.cameraFPS = meter.fps
        s.lateCameraFrames = meter.lateFrames
        s.inferenceInterval = rate.interval
        s.endToEndMsP50 = Percentile.of(e2eWindow, 0.5) ?? 0
        s.endToEndMsP90 = Percentile.of(e2eWindow, 0.9) ?? 0
        s.inferenceMsP90 = Percentile.of(inferenceWindow, 0.9) ?? 0
        s.inferenceMs = pending.inferenceMs
        s.totalMs = pending.totalMs
        s.framesAnalysed = pending.framesAnalysed
        s.inferencePerSecond = pending.inferencePerSecond
        s.tracksCreated = lastTrackID
        s.stateChanges = pending.stateChanges
        s.groundMeasured = pending.groundMeasured
        s.groundEstimated = pending.groundEstimated
        s.groundImageOnly = pending.groundImageOnly
        s.groundNone = pending.groundNone
        if s != stats { stats = s }
    }

    private func makeContext(_ frame: ARFrame, tracking: TrackingStateCode) -> LiveFrameContext {
        let res = frame.camera.imageResolution
        return LiveFrameContext(
            sessionID: controller.arSessionId, timestamp: frame.timestamp, orientation: controller.currentOrientation,
            sensorSize: PixelSize(width: Int(res.width), height: Int(res.height)),
            intrinsics: CameraIntrinsics(frame.camera.intrinsics), cameraTransform: frame.camera.transform,
            trackingState: tracking, hasSceneDepth: frame.sceneDepth != nil
        )
    }

    private func didInfer(_ r: LocalInferenceResult, buffer: CVPixelBuffer, epoch: Int) {
        inFlight = false
        // Results from an earlier AR session/epoch, or after pause/stop, are discarded.
        guard r.frame.sessionID == controller.arSessionId, epoch == controller.epoch,
              status == .running || status == .starting || status == .throttled else { return }
        if status == .starting { status = .running }
        lastAnalysed = (r.frame, buffer)
        lastMapSize = PixelSize(width: r.map.width, height: r.map.height)
        let e2e = (ProcessInfo.processInfo.systemUptime - r.frame.timestamp) * 1000
        e2eWindow.append(e2e); if e2eWindow.count > 120 { e2eWindow.removeFirst(e2eWindow.count - 120) }
        inferenceWindow.append(r.inferenceMs); if inferenceWindow.count > 120 { inferenceWindow.removeFirst(inferenceWindow.count - 120) }
        pending.inferenceMs = pending.framesAnalysed == 0 ? r.inferenceMs : 0.8 * pending.inferenceMs + 0.2 * r.inferenceMs
        pending.totalMs = pending.framesAnalysed == 0 ? r.totalMs : 0.8 * pending.totalMs + 0.2 * r.totalMs
        pending.framesAnalysed += 1
        rateWindow.append(r.frame.timestamp)
        rateWindow.removeAll { r.frame.timestamp - $0 > 2 }
        pending.inferencePerSecond = Double(rateWindow.count) / 2

        let previous = tracker.tracks.first?.frame
        let predict: (UprightPoint) -> UprightPoint = previous.map { p in
            OverlayProjection.uprightMotion(orientation: r.frame.orientation, sensorSize: r.frame.sensorSize,
                                           intrinsics: r.frame.intrinsics, from: p.cameraTransform, to: r.frame.cameraTransform)
        } ?? { $0 }
        tracker.update(instances: r.instances, frame: r.frame, predict: predict)
        lastTrackID = max(lastTrackID, tracker.tracks.map(\.id).max() ?? 0)
        locateOnFloor(frame: r.frame)
        updatePassage(r)
        reassess(immediate: false)
        expireCloudOnly(now: r.frame.timestamp)
    }

    /// Raycasts each visible track's floor footprint (left/right contact points) against horizontal planes and merges
    /// the hits into the track's smoothed world points (a miss keeps the last points for ≤ 2 frames).
    private func locateOnFloor(frame: LiveFrameContext) {
        let projection = currentProjection(for: frame)
        let camY = currentCamera.columns.3.y
        for t in tracker.tracks where tracker.isVisible(t) || t.hits == 1 {
            guard t.instance.floorContact >= traversal.minFloorContact else {
                tracker.setGroundPoints(nil, for: t.id)
                continue
            }
            var points: [SIMD3<Float>] = []
            var quality = GeometryQuality.measuredPlane
            for p in [t.instance.footprint.left, t.instance.footprint.right] {
                let screen = projection.apply(p)
                guard screen.x.isFinite, screen.y.isFinite else { continue }
                var hit = controller.arView.raycast(from: screen, allowing: .existingPlaneGeometry, alignment: .horizontal).first
                if hit == nil {
                    hit = controller.arView.raycast(from: screen, allowing: .estimatedPlane, alignment: .horizontal).first
                    quality = .estimatedPlane
                }
                guard let h = hit else { continue }
                let w = SIMD3(h.worldTransform.columns.3.x, h.worldTransform.columns.3.y, h.worldTransform.columns.3.z)
                // Floor sanity: at least 0.5 m below the camera (not a table top) and within 8 m.
                guard camY - w.y > 0.5, simd_distance(w, SIMD3(currentCamera.columns.3.x, camY, currentCamera.columns.3.z)) < 8 else { continue }
                points.append(w)
            }
            tracker.setGroundPoints(points.count == 2 ? GroundTrackPoints(left: points[0], right: points[1], quality: quality) : nil, for: t.id)
        }
    }

    private func reassess(immediate: Bool) {
        let trackingNormal = trackingState.isNormal
        var out: [LiveRenderItem] = []
        var g = (measured: 0, estimated: 0, image: 0, none: 0)
        var changes = 0
        for t in tracker.tracks {
            changes += t.stateChanges
            guard tracker.isVisible(t) else { continue }
            let ground = t.groundPoints?.relation(cameraTransform: currentCamera)
            tracker.setGround(ground, for: t.id)
            let raw = traversal.assess(TraversabilityInput(
                objectClass: t.objectClass, ground: ground, footprint: t.instance.footprint, floorContact: t.instance.floorContact,
                semantic: t.semantic, confirmed: tracker.isConfirmed(t), trackingNormal: trackingNormal,
                passageRelation: passageRelation(for: t)
            ), needs: needs)
            let a = tracker.filteredAssessment(raw, for: t.id, immediate: immediate)
            switch a.geometry {
            case .measuredPlane: g.measured += 1
            case .estimatedPlane: g.estimated += 1
            case .imageOnly: g.image += 1
            case .none: g.none += 1
            }
            var track = t
            track.ground = ground
            track.assessment = a
            let style = OverlayStyle(a.state)
            guard style != .neutral || diagnosticMode else { continue }
            // "Position unclear" is drawn only when it could be in front of the person; elsewhere it is clutter.
            guard style != .unknown || diagnosticMode || Self.couldBeAhead(t.instance.rect) else { continue }
            out.append(LiveRenderItem(id: t.id, track: track, style: style, contours: MaskContour.loops(of: t.instance.mask)))
        }
        // Fade-out: an object drawn last time but missed now gets one more faint outline (never a stale filled mask).
        let nowIDs = Set(out.map(\.id))
        let previous = items
        let alive = Set(tracker.tracks.map(\.id))
        fading = previous.filter { !nowIDs.contains($0.id) && shownIDs.contains($0.id) && alive.contains($0.id) }
        shownIDs = nowIDs
        items = out.sorted { ($0.track.assessment?.state.rank ?? 0) > ($1.track.assessment?.state.rank ?? 0) }
        pending.groundMeasured = g.measured
        pending.groundEstimated = g.estimated
        pending.groundImageOnly = g.image
        pending.groundNone = g.none
        pending.stateChanges = changes
        generation += 1
    }

    /// The lower-central part of the upright image, where the floor ahead usually is.
    nonisolated static func couldBeAhead(_ r: UprightRect) -> Bool {
        r.x1 >= 0.25 && r.x0 <= 0.75 && r.y1 >= 0.55
    }

    private func currentProjection(for maskFrame: LiveFrameContext?) -> OverlayProjection {
        guard let f = maskFrame else { return .identity }
        return OverlayProjection(
            orientation: f.orientation, sensorSize: f.sensorSize, intrinsics: f.intrinsics,
            maskCameraTransform: f.cameraTransform, currentCameraTransform: currentCamera,
            displayTransform: currentDisplay, viewSize: viewSize
        )
    }

    private func emitRenderFrame() {
        guard let renderTick else { return }
        let maskFrame = items.first?.track.frame
        let approx: [(CloudOnlyObservation, OverlayProjection)] = cloudOnly.compactMap { c in
            guard c.box != nil, OverlayProjection.rotationAngle(from: c.frame.cameraTransform, to: currentCamera) < 0.09 else { return nil }
            return (c, currentProjection(for: c.frame))
        }
        var frame = LiveRenderFrame(
            generation: generation, viewSize: viewSize, projection: currentProjection(for: maskFrame),
            mapSize: lastMapSize, items: items, fading: fading.map { ($0, currentProjection(for: $0.track.frame)) }, approximate: approx
        )
        frame.passage = trackingState.isNormal ? passage : .unavailable
        frame.diagnostic = diagnosticMode
        if passage.passage != nil, viewSize.width > 0 {
            frame.ground = GroundOverlayProjection(
                cameraTransform: currentCamera, intrinsics: currentIntrinsics, sensorSize: currentSensorSize,
                displayTransform: currentDisplay, viewSize: viewSize
            )
        }
        renderTick(frame)
    }

    // MARK: Path first (docs/path-first/04 §3–5)

    /// Ground evidence from this inference → session ground grid → local candidate passage. Falls back to the
    /// image-space band when there is no trustworthy floor plane or tracking is limited (no metric claim then).
    private func updatePassage(_ r: LocalInferenceResult) {
        guard let engine else { return }
        let grid = GroundClassGrid(map: r.map, labelMap: engine.adapter.labelMap)
        let image = imageAnalyzer.analyze(grid)
        if case .passage(let p) = image { imagePassage = (p, r.frame) } else { imagePassage = nil }
        if gridSession != r.frame.sessionID { groundGrid.reset(); gridSession = r.frame.sessionID }

        guard r.frame.trackingState.isNormal, trackingState.isNormal, let floor = estimateFloor() else {
            floorSupport = nil
            setPassage(.imageOnly(image))
            return
        }
        floorSupport = floor.support
        let obs = projector.observations(grid: grid, frame: r.frame, floor: floor)
        let cam = SIMD3(currentCamera.columns.3.x, currentCamera.columns.3.y, currentCamera.columns.3.z)
        groundGrid.integrate(obs, floor: floor, now: r.frame.timestamp, camera: cam)
        let planned = planner.plan(grid: groundGrid, cameraTransform: currentCamera, now: r.frame.timestamp, analysisWidthM: needs.corridorWidthM)
        // Floor seen only in the image (no projected ground near the person): keep the honest image-only state.
        if planned == .noObservedStart || planned == .unavailable, case .passage = image {
            setPassage(.imageOnly(image))
        } else {
            setPassage(planned)
        }
    }

    private func setPassage(_ new: PassageAssessment) {
        func kind(_ a: PassageAssessment) -> Int {
            switch a {
            case .candidate: 0
            case .blocked: 1
            case .noObservedStart: 2
            case .imageOnly: 3
            case .unavailable: 4
            }
        }
        let k = kind(new)
        if k == kind(passage) || k == 1 || passage == .unavailable || pendingPassageKind == k {
            pendingPassageKind = nil
            passage = new
        } else {
            pendingPassageKind = k
        }
    }

    /// The floor plane from ARKit's horizontal plane anchors (classified floor first), smoothed; else ARKit's
    /// estimated plane under the image centre-bottom (rough). nil = no trustworthy floor.
    private func estimateFloor() -> FloorPlane? {
        let camY = currentCamera.columns.3.y
        let anchors = controller.session.currentFrame?.anchors.compactMap { $0 as? ARPlaneAnchor } ?? []
        let candidates = anchors.filter { $0.alignment == .horizontal }.map { a in
            PlaneCandidate(
                y: a.transform.columns.3.y + a.center.y, area: a.planeExtent.width * a.planeExtent.height,
                classifiedFloor: ARPlaneAnchor.isClassificationSupported && a.classification == .floor
            )
        }
        var plane = FloorPlaneEstimator.select(candidates, cameraY: camY)
        if plane == nil, viewSize.width > 0 {
            let points = [0.35, 0.5, 0.65].map { CGPoint(x: viewSize.width * $0, y: viewSize.height * 0.85) }
            let ys = points.compactMap { controller.arView.raycast(from: $0, allowing: .estimatedPlane, alignment: .horizontal).first }
                .map { $0.worldTransform.columns.3.y }
                .filter { camY - $0 >= FloorPlaneEstimator.minCameraHeight }
                .sorted()
            if ys.count >= 2 { plane = FloorPlane(y: ys[ys.count / 2], support: .estimatedPlane) }
        }
        guard var p = plane else { return nil }
        if let old = floorY, abs(old - p.y) < 0.15 { p.y = old + (p.y - old) * 0.3 }
        floorY = p.y
        return p
    }

    /// Relation of a track to the current passage (nil = no passage: the Live 2.0 heading band applies).
    private func passageRelation(for t: LiveTrack) -> PassageRelation? {
        if let p = passage.passage, let g = t.groundPoints {
            let half = Float(needs.corridorWidthM) / 2 + planner.marginM
            return PassageRelevance.relation(groundPoints: [g.left, g.right], passage: p, halfNeed: half)
        }
        if case .imageOnly = passage, let (ip, _) = imagePassage, t.instance.floorContact >= traversal.minFloorContact {
            return PassageRelevance.relation(footprint: t.instance.footprint, passage: ip)
        }
        if passage.passage != nil { return .outside } // not on the floor: not part of the passage question
        return nil
    }

    /// The image-space band of the latest analysed frame (for the "image only" state), with its frame.
    public var currentImagePassage: (ImagePassage, LiveFrameContext)? { imagePassage }

    // MARK: Cloud hand-off

    /// The latest analysed frame as an upright JPEG (long edge ≤ 768, no metadata) plus the local detections at that
    /// frame. nil when nothing has been analysed yet. Encoding runs off the main thread.
    public func cloudCandidate() async -> (frameID: UUID, jpeg: Data, size: PixelSize, detections: [(ref: String, label: String, box: UprightRect, inPath: Bool?)], snapshot: CloudFrameSnapshot)? {
        guard let (frame, buffer) = lastAnalysed else { return nil }
        let rotated = frame.orientation.swapsAxes ? frame.sensorSize.transposed : frame.sensorSize
        let scale = min(1, 768.0 / Double(rotated.longEdge))
        let size = PixelSize(width: Int((Double(rotated.width) * scale).rounded()), height: Int((Double(rotated.height) * scale).rounded()))
        let visible = tracker.tracks.filter { tracker.isVisible($0) && $0.frame.id == frame.id }
        let detections = visible.prefix(20).map { t in
            (ref: t.ref, label: t.label, box: t.instance.rect,
             inPath: t.assessment.map { $0.state == .observedObstruction || $0.has(.inEstimatedPath) })
        }
        let snapshot = CloudFrameSnapshot(
            frame: frame, trackBoxes: Dictionary(uniqueKeysWithValues: visible.map { ($0.id, $0.instance.rect) }), sentAt: frame.timestamp
        )
        let box = UncheckedBuffer(buffer: buffer)
        let encoder = UncheckedEncoder(encoder: encoder)
        let jpeg: Data? = await Task.detached(priority: .utility) {
            guard let image = try? encoder.encoder.uprightImage(box.buffer, orientation: frame.orientation, size: size) else { return nil }
            return try? UprightJPEGEncoder.jpegData(image, quality: 0.75)
        }.value
        guard let jpeg else { return nil }
        snapshots[frame.id] = snapshot
        return (frame.id, jpeg, size, Array(detections), snapshot)
    }

    /// Applies a cloud answer for `frameID`. Returns false when it was stale (older session, too old, unknown frame).
    @discardableResult
    public func applyCloud(frameID: UUID, observations: [CloudObservationCode], isFixture: Bool, now: TimeInterval) -> Bool {
        guard let snapshot = snapshots.removeValue(forKey: frameID), snapshot.frame.sessionID == controller.arSessionId else { return false }
        let live = Set(tracker.tracks.map(\.id))
        guard let outcome = CloudFusion.associate(observations, snapshot: snapshot, liveTrackIDs: live, now: now, isFixture: isFixture) else { return false }
        for (id, hint) in outcome.hints { tracker.setSemantic(hint, for: id) }
        cloudOnly = outcome.unmatched.map {
            CloudOnlyObservation(id: UUID(), observation: $0, box: $0.box.flatMap(UprightRect.init), frame: snapshot.frame, receivedAt: now)
        }
        reassess(immediate: false)
        return true
    }

    public var currentTimestamp: TimeInterval { lastAnalysed?.frame.timestamp ?? ProcessInfo.processInfo.systemUptime }
    public var currentPose: simd_float4x4 { currentCamera }
    public var visibleTrackIDs: Set<Int> { Set(items.map(\.id)) }

    private func expireCloudOnly(now: TimeInterval) {
        let kept = cloudOnly.filter { now - $0.receivedAt < 8 && $0.frame.sessionID == controller.arSessionId }
        if kept.count != cloudOnly.count { cloudOnly = kept }
        snapshots = snapshots.filter { now - $0.value.sentAt < CloudFusion.maxResultAge }
    }
}

/// `UprightJPEGEncoder` used from one detached task at a time (CIContext is thread-safe).
struct UncheckedEncoder: @unchecked Sendable {
    let encoder: UprightJPEGEncoder
}
