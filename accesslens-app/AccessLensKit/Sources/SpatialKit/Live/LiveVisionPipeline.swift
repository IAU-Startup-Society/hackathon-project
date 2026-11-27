import ARKit
import CoreGraphics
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
    /// Approximate cloud-only boxes (dashed, labelled) with their own projection.
    public var approximate: [(CloudOnlyObservation, OverlayProjection)]
}

/// Measured pipeline numbers (shown in the diagnostic panel; recorded in docs/live-2/05 only from device runs).
public struct LiveStats: Sendable, Equatable {
    public var inferenceMs: Double = 0
    public var totalMs: Double = 0
    public var inferencePerSecond: Double = 0
    public var framesAnalysed = 0
    public var thermal: ProcessInfo.ThermalState = .nominal
    public var modelName: String = "—"
}

/// The live Lens pipeline (docs/live-2/02-architecture.md): ARKit frame → scheduler (latest frame wins, one inference in
/// flight) → on-device segmentation → instances → tracking → floor raycasts → traversability → render state.
/// Main actor; inference runs on `SegmentationEngine`'s own queue. Reuses the AR session's `capturedImage` (no second
/// camera session).
@MainActor
@Observable
public final class LiveVisionPipeline {
    public enum LocalStatus: Equatable, Sendable {
        case idle
        case starting
        case running
        case paused
        /// Thermal state serious/critical: local inference slowed or stopped.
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
    public private(set) var stats = LiveStats()
    public private(set) var trackingState: TrackingStateCode = .notAvailable
    /// The person's needs; changing them re-assesses immediately.
    public var needs: MobilityNeeds = .unspecified {
        didSet { if needs != oldValue { reassess() } }
    }
    /// Show objects outside the path as neutral outlines.
    public var diagnosticMode = false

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

    /// Seconds between local inference starts (≈12 Hz target; slowed when hot). A target, not a measurement.
    @ObservationIgnored public var minInferenceInterval: TimeInterval = 1.0 / 12

    public init(controller: ARSessionController, engine: SegmentationEngine?) {
        self.controller = controller
        self.engine = engine
        if let engine { stats.modelName = engine.adapter.descriptor.name }
    }

    /// Loads the bundled model (or reports it missing). Call once.
    public static func makeEngine(bundle: Bundle = .main) -> Result<SegmentationEngine, SegmentationError> {
        guard let url = CoreMLSemanticSegmenter.bundledModelURL(in: bundle) else { return .failure(.modelMissing) }
        do {
            return .success(SegmentationEngine(adapter: try CoreMLSemanticSegmenter(modelURL: url)))
        } catch let e as SegmentationError {
            return .failure(e)
        } catch {
            return .failure(.modelLoadFailed(String(describing: error)))
        }
    }

    public var hasLocalModel: Bool { engine != nil }

    // MARK: Lifecycle

    /// Starts consuming AR frames (the AR session itself is started by the Lens).
    public func start(engineResult: Result<SegmentationEngine, SegmentationError>?) {
        if let engineResult {
            switch engineResult {
            case .success(let e): engine = e; stats.modelName = e.adapter.descriptor.name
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
        tracker.reset()
        items = []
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
        tracker.reset()
        items = []
        cloudOnly = []
        snapshots = [:]
        lastAnalysed = nil
        inFlight = false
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
        viewSize = controller.arView.bounds.size
        let interface = controller.arView.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
        currentDisplay = frame.displayTransform(for: interface, viewportSize: viewSize)

        let now = frame.timestamp
        let thermal = ProcessInfo.processInfo.thermalState
        if thermal != stats.thermal { stats.thermal = thermal }
        var interval = minInferenceInterval
        if thermal == .serious { interval = 0.5 }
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
        if let engine, !inFlight, status == .running || status == .starting,
           now - lastInferenceStart >= interval, viewSize.width > 0,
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
        stats.inferenceMs = stats.framesAnalysed == 0 ? r.inferenceMs : 0.8 * stats.inferenceMs + 0.2 * r.inferenceMs
        stats.totalMs = stats.framesAnalysed == 0 ? r.totalMs : 0.8 * stats.totalMs + 0.2 * r.totalMs
        stats.framesAnalysed += 1
        rateWindow.append(r.frame.timestamp)
        rateWindow.removeAll { r.frame.timestamp - $0 > 2 }
        stats.inferencePerSecond = Double(rateWindow.count) / 2

        let previous = tracker.tracks.first?.frame
        let predict: (UprightPoint) -> UprightPoint = previous.map { p in
            OverlayProjection.uprightMotion(orientation: r.frame.orientation, sensorSize: r.frame.sensorSize,
                                           intrinsics: r.frame.intrinsics, from: p.cameraTransform, to: r.frame.cameraTransform)
        } ?? { $0 }
        tracker.update(instances: r.instances, frame: r.frame, predict: predict)
        locateOnFloor(frame: r.frame)
        reassess()
        expireCloudOnly(now: r.frame.timestamp)
    }

    /// Raycasts each visible track's floor footprint (left/right contact points) against horizontal planes.
    private func locateOnFloor(frame: LiveFrameContext) {
        let projection = currentProjection(for: frame)
        let camY = currentCamera.columns.3.y
        for t in tracker.tracks where tracker.isVisible(t) && t.instance.floorContact >= traversal.minFloorContact {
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
            let ground = points.count == 2 ? GroundRelation.make(worldPoints: points, cameraTransform: currentCamera, quality: quality) : nil
            tracker.setGround(ground, for: t.id)
        }
    }

    private func reassess() {
        let trackingNormal = trackingState.isNormal
        var out: [LiveRenderItem] = []
        for t in tracker.tracks where tracker.isVisible(t) {
            let a = traversal.assess(TraversabilityInput(
                objectClass: t.objectClass, ground: t.ground, footprint: t.instance.footprint, floorContact: t.instance.floorContact,
                semantic: t.semantic, confirmed: tracker.isConfirmed(t), trackingNormal: trackingNormal
            ), needs: needs)
            tracker.setAssessment(a, for: t.id)
            var track = t
            track.assessment = a
            let style = OverlayStyle(a.state)
            guard style != .neutral || diagnosticMode else { continue }
            out.append(LiveRenderItem(id: t.id, track: track, style: style, contours: MaskContour.loops(of: t.instance.mask)))
        }
        items = out.sorted { ($0.track.assessment?.state.rank ?? 0) > ($1.track.assessment?.state.rank ?? 0) }
        generation += 1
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
        renderTick(LiveRenderFrame(
            generation: generation, viewSize: viewSize, projection: currentProjection(for: maskFrame),
            mapSize: lastMapSize, items: items, approximate: approx
        ))
    }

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
        reassess()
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
