import CoreGraphics
import Domain
import Foundation
import SpatialKit

/// A captured frame ready for upload, plus the id SpatialKit keeps its 60 s keyframe context under.
public struct CapturedFrame: Sendable {
    public var upload: FrameUpload
    /// SpatialKit frame id (= `clientFrameId`); `nil` for photos (no anchoring).
    public var keyframeId: UUID?

    public init(upload: FrameUpload, keyframeId: UUID?) {
        self.upload = upload
        self.keyframeId = keyframeId
    }
}

/// What `LensModel` needs from the AR session. `ARLensCamera` wraps SpatialKit's `ARSessionController`; tests use
/// a fake.
@MainActor
public protocol LensCamera: AnyObject {
    var supportsAnchoring: Bool { get }
    var deviceTier: CaptureDeviceTier { get }
    var arSessionId: UUID? { get }
    var trackingState: TrackingStateCode { get }
    var isMovingTooFast: Bool { get }
    func start()
    func leave()
    func captureKeyframe() async throws -> CapturedFrame
    func place(findingId: UUID, featureType: String, bbox: [Double], keyframeId: UUID) async -> FindingPlacement
    func placeAtCentre(findingId: UUID, featureType: String) -> FindingPlacement
    func placeByTap(findingId: UUID, featureType: String, at point: CGPoint) -> FindingPlacement
    func remove(findingId: UUID)
    func discardKeyframe(_ keyframeId: UUID) async
}

/// Live AR camera over SpatialKit (09 §3). On the Simulator / Tier C `supportsAnchoring` is false and Lens uses
/// photo mode.
@MainActor
public final class ARLensCamera: LensCamera {
    public let controller: ARSessionController

    public init(controller: ARSessionController = ARSessionController()) {
        self.controller = controller
    }

    public var supportsAnchoring: Bool { controller.tier.supportsWorldTracking }
    public var deviceTier: CaptureDeviceTier { CaptureDeviceTier(rawValue: controller.tier.rawValue) ?? .photoOnly }
    public var arSessionId: UUID? { supportsAnchoring ? controller.arSessionId : nil }
    public var trackingState: TrackingStateCode { controller.trackingState }
    public var isMovingTooFast: Bool { controller.isMovingTooFast }

    public func start() { controller.start() }
    public func leave() { controller.leaveLens() }

    public func captureKeyframe() async throws -> CapturedFrame {
        let keyframe = try await controller.captureKeyframe()
        let m = keyframe.meta
        let meta = FrameMetadata(
            clientFrameId: m.clientFrameId, capturedAt: m.capturedAt, orientation: m.orientation,
            imageWidth: m.imageWidth, imageHeight: m.imageHeight, sensorWidth: m.sensorWidth, sensorHeight: m.sensorHeight,
            cameraIntrinsics: m.cameraIntrinsics.map(Double.init), trackingState: m.trackingState, hasSceneDepth: m.hasSceneDepth
        )
        return CapturedFrame(upload: FrameUpload(jpeg: keyframe.jpeg, meta: meta), keyframeId: m.clientFrameId)
    }

    public func place(findingId: UUID, featureType: String, bbox: [Double], keyframeId: UUID) async -> FindingPlacement {
        await controller.placeFinding(observationId: findingId, featureType: featureType, bbox: bbox, frameId: keyframeId)
    }

    public func placeAtCentre(findingId: UUID, featureType: String) -> FindingPlacement {
        controller.placeAtCentre(observationId: findingId, featureType: featureType)
    }

    public func placeByTap(findingId: UUID, featureType: String, at point: CGPoint) -> FindingPlacement {
        controller.placeByTap(observationId: findingId, featureType: featureType, at: point)
    }

    public func remove(findingId: UUID) { controller.removeFinding(observationId: findingId) }
    public func discardKeyframe(_ keyframeId: UUID) async { await controller.discardKeyframe(keyframeId) }
}

extension AnchorPlacementRecord {
    /// The API record for a SpatialKit placement (`frame_kind = ar_session`, `frame_ref = arSessionId`).
    init(_ record: AnchorRecord, deviceModel: String?) {
        self.init(
            observationId: record.observationId,
            frameKind: record.frameKind,
            frameRef: record.arSessionId.uuidString.lowercased(),
            transform: record.transform.map(Double.init),
            placementMethod: .make(rawValue: record.placementMethod.rawValue),
            trackingState: record.trackingState.rawValue,
            deviceModel: deviceModel
        )
    }
}

enum DeviceModel {
    /// Hardware identifier such as `iPhone14,5` (no user data); `nil` on the Simulator.
    static var identifier: String? {
        #if targetEnvironment(simulator)
        return nil
        #else
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return machine.isEmpty ? nil : String(machine.prefix(64))
        #endif
    }
}
