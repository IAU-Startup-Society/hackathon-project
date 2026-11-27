import ARKit
import Foundation
import Observation
import RealityKit
import UIKit

extension DeviceTier {
    /// Runtime tier detection (09 §2). Camera permission is not checked here: LensFeature falls back to photo mode
    /// when the camera is denied.
    public static func detect() -> DeviceTier {
        #if targetEnvironment(simulator)
        return .photoOnly
        #else
        guard ARWorldTrackingConfiguration.isSupported else { return .photoOnly }
        return ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) ? .lidar : .ar
        #endif
    }
}

extension FrameOrientation {
    /// Rotation that makes `capturedImage` upright for an interface orientation (portrait → `.right`).
    public init(interfaceOrientation: UIInterfaceOrientation) {
        switch interfaceOrientation {
        case .landscapeRight: self = .up
        case .landscapeLeft: self = .down
        case .portraitUpsideDown: self = .left
        default: self = .right
        }
    }
}

/// Errors from `ARSessionController.captureKeyframe()`.
public enum SpatialCaptureError: Error, Sendable, Equatable {
    /// Tier C / Simulator, or the session is not running.
    case arUnavailable
    /// ARKit has not delivered a frame yet.
    case noFrame
    /// The frame could not be copied or encoded.
    case captureFailed
}

/// Placement of one finding: the anchor record for the API plus the marker it ended up on.
public enum FindingPlacement: Sendable, Equatable {
    case placed(AnchorRecord, MarkerOutcome)
    case notPlaced(NotPlacedReason)

    public var reason: NotPlacedReason? {
        if case .notPlaced(let reason) = self { reason } else { nil }
    }
}

/// The Lens AR session (09 §3.1, P02-T07): world tracking with planes, scene depth + mesh + occlusion on Tier A,
/// coaching overlay, tracking state, session epoch, motion warning, keyframe capture and marker placement.
///
/// Lifecycle for LensFeature: `start()` on entering Lens → `captureKeyframe()` on Analyze → `placeFinding(…)`
/// per returned region hint → `placeByTap` / `placeAtCentre` for "Not placed" findings → `removeFinding` on
/// reject → `leaveLens()` on exit. `pause()` / `resume()` for app backgrounding. Host the view with
/// `ARViewContainer(controller:)`. On the Simulator and AR-less devices `tier == .photoOnly` and every AR call is
/// a safe no-op / `.arUnavailable`.
@MainActor
@Observable
public final class ARSessionController: NSObject {
    public let tier: DeviceTier
    /// Tracking state (wire value). `.notAvailable` until the session runs.
    public private(set) var trackingState: TrackingStateCode = .notAvailable
    /// Increments on reset, interruption (incl. pause/resume) and on entering `limited(.relocalizing)`.
    public private(set) var epoch = 0
    /// New for every `start()` / `reset()`; `frame_ref` of `ar_session` anchors and `arSessionId` of the scan.
    public private(set) var arSessionId = UUID()
    public private(set) var isRunning = false
    /// `false` after `leaveLens()`; automatic placement is refused then (09 §3.4).
    public private(set) var isLensActive = false
    /// Translational speed > 0.8 m/s sustained ~2 s: show "Stop moving while scanning", disable Analyze (09 §3.7).
    public private(set) var isMovingTooFast = false
    /// The coaching overlay is showing (tracking limited).
    public private(set) var isCoachingActive = false
    /// Last session failure (`ARError` description), for diagnostics.
    public private(set) var lastErrorDescription: String?
    /// Whether mesh occlusion is enabled (Tier A with scene reconstruction).
    public private(set) var usesMeshOcclusion = false

    /// Smoothed camera speed in m/s (not observed: changes every frame).
    @ObservationIgnored public private(set) var cameraSpeed: Float = 0

    /// Live 2.0: called on the main thread for every AR frame (`LiveVisionPipeline`). The observer must not retain
    /// the `ARFrame`; it copies what it needs (09 §3.2 step 2).
    @ObservationIgnored public var frameObserver: (@MainActor (ARFrame) -> Void)?

    /// Keyframe encoder and 60 s context store.
    @ObservationIgnored public let keyframes = KeyframeCapture()
    public let markers: MarkerStore
    public let labels: MarkerLabelProjector

    /// The RealityKit view (created once, reused by `ARViewContainer`).
    @ObservationIgnored public let arView: ARView
    @ObservationIgnored private let resolver: AnchorResolver
    @ObservationIgnored private var coachingView: ARCoachingOverlayView?
    @ObservationIgnored private var epochTracker = SessionEpochTracker()
    @ObservationIgnored private var motion = MotionSpeedEstimator()

    public var session: ARSession { arView.session }

    public init(tier: DeviceTier = .detect()) {
        self.tier = tier
        #if targetEnvironment(simulator)
        arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        #else
        arView = ARView(frame: .zero, cameraMode: tier.supportsWorldTracking ? .ar : .nonAR, automaticallyConfigureSession: false)
        #endif
        markers = MarkerStore(arView: tier.supportsWorldTracking ? arView : nil)
        labels = MarkerLabelProjector()
        resolver = AnchorResolver(arView: tier.supportsWorldTracking ? arView : nil)
        super.init()
        guard tier.supportsWorldTracking else { return }
        arView.session.delegate = self
        arView.renderOptions.insert(.disableMotionBlur)
        installCoachingOverlay()
    }

    // MARK: Lifecycle

    /// Enter Lens: fresh session (new `arSessionId`, tracking reset, anchors removed).
    public func start() {
        isLensActive = true
        runFresh()
    }

    /// Reset tracking (user action or coaching request): new `arSessionId`, epoch +1, markers and keyframes dropped.
    public func reset() {
        runFresh()
    }

    /// Pause (app backgrounded, sheet covering the camera). Keyframes taken before are stale after `resume()`.
    public func pause() {
        guard tier.supportsWorldTracking, isRunning else { return }
        session.pause()
        isRunning = false
    }

    /// Resume after `pause()` without resetting the world; counts as an interruption for the epoch.
    public func resume() {
        guard tier.supportsWorldTracking, isLensActive, !isRunning else { return }
        epochTracker.sessionWasInterrupted()
        epoch = epochTracker.epoch
        motion.reset()
        session.run(makeConfiguration())
        isRunning = true
    }

    /// Leave Lens: pause, refuse further automatic placement, drop markers and stored keyframes.
    public func leaveLens() {
        isLensActive = false
        pause()
        markers.removeAll()
        labels.clear()
        let keyframes = keyframes
        Task { await keyframes.discardAll() }
    }

    private func runFresh() {
        guard tier.supportsWorldTracking else { return }
        epochTracker.sessionWasReset()
        epoch = epochTracker.epoch
        arSessionId = UUID()
        motion.reset()
        isMovingTooFast = false
        markers.forgetAll()
        labels.clear()
        let keyframes = keyframes
        Task { await keyframes.discardAll() }
        session.run(makeConfiguration(), options: [.resetTracking, .removeExistingAnchors])
        isRunning = true
    }

    func makeConfiguration() -> ARWorldTrackingConfiguration {
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        usesMeshOcclusion = false
        if tier == .lidar {
            if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                config.frameSemantics.insert(.sceneDepth)
            }
            if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
                config.sceneReconstruction = .mesh
                arView.environment.sceneUnderstanding.options.insert(.occlusion)
                usesMeshOcclusion = true
            }
        }
        return config
    }

    private func installCoachingOverlay() {
        let coaching = ARCoachingOverlayView()
        coaching.session = session
        coaching.goal = .tracking
        coaching.activatesAutomatically = true
        coaching.delegate = self
        coaching.translatesAutoresizingMaskIntoConstraints = false
        arView.addSubview(coaching)
        NSLayoutConstraint.activate([
            coaching.leadingAnchor.constraint(equalTo: arView.leadingAnchor),
            coaching.trailingAnchor.constraint(equalTo: arView.trailingAnchor),
            coaching.topAnchor.constraint(equalTo: arView.topAnchor),
            coaching.bottomAnchor.constraint(equalTo: arView.bottomAnchor),
        ])
        coachingView = coaching
    }

    // MARK: Keyframes

    /// Upright orientation for the current interface orientation (portrait → `.right`).
    public var currentOrientation: FrameOrientation {
        guard let scene = arView.window?.windowScene else { return .right }
        return FrameOrientation(interfaceOrientation: scene.effectiveGeometry.interfaceOrientation)
    }

    /// Copies the current frame immediately (the `ARFrame` is not retained) and encodes it off the main thread.
    /// Tracking that is not `normal` does not block capture; the context records it and automatic placement is
    /// refused later (09 §3.2 step 1).
    public func captureKeyframe() async throws -> CapturedKeyframe {
        guard tier.supportsWorldTracking, isRunning else { throw SpatialCaptureError.arUnavailable }
        guard let snapshot = makeSnapshot() else { throw SpatialCaptureError.noFrame }
        do {
            return try await keyframes.process(snapshot)
        } catch {
            throw SpatialCaptureError.captureFailed
        }
    }

    private func makeSnapshot() -> FrameSnapshot? {
        guard let frame = session.currentFrame else { return nil }
        return FrameSnapshot.copy(of: frame, epoch: epoch, orientation: currentOrientation, includeDepth: tier == .lidar)
    }

    /// Drops a keyframe context once all its findings are handled (it also expires after 60 s).
    public func discardKeyframe(_ frameId: UUID) async {
        await keyframes.discard(frameId)
    }

    // MARK: Placement

    /// Automatic placement of one finding from its keyframe (09 §3.3–§3.4). `.notPlaced(.keyframeExpired)` when
    /// the context is gone; then offer tap-to-place.
    public func placeFinding(observationId: UUID, featureType: String, box: NormalizedBox, frameId: UUID) async -> FindingPlacement {
        guard tier.supportsWorldTracking else { return .notPlaced(.arUnavailable) }
        guard let context = await keyframes.context(for: frameId) else { return .notPlaced(.keyframeExpired) }
        let resolution = resolver.resolve(
            context: context, box: box, featureType: featureType, currentEpoch: epoch, isLensActive: isLensActive
        )
        return commit(resolution, observationId: observationId, featureType: featureType, trackingState: context.trackingState)
    }

    /// Same as above with the API's `regionHint.bbox`; `.invalidRegion` for a malformed box.
    public func placeFinding(observationId: UUID, featureType: String, bbox: [Double], frameId: UUID) async -> FindingPlacement {
        guard let box = NormalizedBox(bbox: bbox) else { return .notPlaced(.invalidRegion) }
        return await placeFinding(observationId: observationId, featureType: featureType, box: box, frameId: frameId)
    }

    /// Tap-to-place at a point in `ARView` coordinates, in the current frame (09 §3.3 step 8).
    public func placeByTap(observationId: UUID, featureType: String, at point: CGPoint) -> FindingPlacement {
        guard tier.supportsWorldTracking, isRunning else { return .notPlaced(.arUnavailable) }
        return commit(resolver.resolveTap(at: point), observationId: observationId, featureType: featureType, trackingState: trackingState)
    }

    /// "Place at centre" (also the VoiceOver path).
    public func placeAtCentre(observationId: UUID, featureType: String) -> FindingPlacement {
        guard tier.supportsWorldTracking, isRunning else { return .notPlaced(.arUnavailable) }
        return commit(resolver.resolveCentre(), observationId: observationId, featureType: featureType, trackingState: trackingState)
    }

    /// Finding rejected: remove it from its marker (and the marker when empty).
    public func removeFinding(observationId: UUID) {
        markers.remove(observationId: observationId)
    }

    private func commit(_ resolution: AnchorResolution, observationId: UUID, featureType: String, trackingState: TrackingStateCode) -> FindingPlacement {
        switch resolution {
        case .notPlaced(let reason):
            return .notPlaced(reason)
        case .placed(let transform, let method):
            switch markers.add(observationId: observationId, featureType: featureType, transform: transform, method: method) {
            case .failure(let reason):
                return .notPlaced(reason)
            case .success(let outcome):
                let record = AnchorRecord(
                    observationId: observationId, arSessionId: arSessionId, transform: transform,
                    placementMethod: method, trackingState: trackingState
                )
                return .placed(record, outcome)
            }
        }
    }

    // MARK: Delegate handling

    private func handle(frameTime: TimeInterval, cameraTransform: simd_float4x4) {
        if motion.add(position: cameraTransform.translation, at: frameTime) {
            isMovingTooFast = motion.isMovingTooFast
        }
        cameraSpeed = motion.speed
        labels.tick(time: frameTime, arView: arView, markers: markers)
    }

    private func handle(tracking: TrackingStateCode) {
        if tracking != trackingState { trackingState = tracking }
        if epochTracker.trackingChanged(to: tracking) { epoch = epochTracker.epoch }
    }
}

// ARKit delivers delegate callbacks on the main queue (`ARSession.delegateQueue` is nil), so the main-actor
// methods satisfy the requirements; `@preconcurrency` adds the runtime check instead of Swift 5 mode.
extension ARSessionController: @preconcurrency ARSessionDelegate {
    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Read two values; the frame is not stored.
        handle(frameTime: frame.timestamp, cameraTransform: frame.camera.transform)
        frameObserver?(frame)
    }

    public func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        handle(tracking: TrackingStateCode(camera.trackingState))
    }

    public func sessionWasInterrupted(_ session: ARSession) {
        epochTracker.sessionWasInterrupted()
        epoch = epochTracker.epoch
    }

    public func sessionInterruptionEnded(_ session: ARSession) {
        motion.reset()
    }

    public func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { true }

    public func session(_ session: ARSession, didFailWithError error: any Error) {
        lastErrorDescription = (error as NSError).localizedDescription
        isRunning = false
        trackingState = .notAvailable
    }
}

extension ARSessionController: @preconcurrency ARCoachingOverlayViewDelegate {
    public func coachingOverlayViewWillActivate(_ coachingOverlayView: ARCoachingOverlayView) {
        isCoachingActive = true
    }

    public func coachingOverlayViewDidDeactivate(_ coachingOverlayView: ARCoachingOverlayView) {
        isCoachingActive = false
    }

    public func coachingOverlayViewDidRequestSessionReset(_ coachingOverlayView: ARCoachingOverlayView) {
        reset()
    }
}
