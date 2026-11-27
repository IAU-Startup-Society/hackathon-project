import CoreVideo
import Foundation
import simd

/// What the device keeps about an analysed keyframe for placing its findings (09 §3.2 step 5). In memory only,
/// for at most `SpatialKit.keyframeLifetime` seconds.
public struct KeyframeContext: Sendable, Identifiable {
    /// Same value as `FrameMeta.clientFrameId`.
    public let frameId: UUID
    /// Pose, intrinsics and the exact upright/scale transform.
    public let geometry: KeyframeGeometry
    public let epoch: Int
    public let trackingState: TrackingStateCode
    /// `ARFrame.timestamp` (system uptime seconds) — the clock used for the 60 s rule.
    public let timestamp: TimeInterval
    public let capturedAt: Date
    /// Tier A only.
    public let depth: DepthSnapshot?
    /// Small upright JPEG (≤ 320 px long edge, no metadata) for the findings tray.
    public let thumbnailJPEG: Data

    public init(
        frameId: UUID,
        geometry: KeyframeGeometry,
        epoch: Int,
        trackingState: TrackingStateCode,
        timestamp: TimeInterval,
        capturedAt: Date,
        depth: DepthSnapshot?,
        thumbnailJPEG: Data
    ) {
        self.frameId = frameId
        self.geometry = geometry
        self.epoch = epoch
        self.trackingState = trackingState
        self.timestamp = timestamp
        self.capturedAt = capturedAt
        self.depth = depth
        self.thumbnailJPEG = thumbnailJPEG
    }

    public var id: UUID { frameId }
    public var cameraTransform: simd_float4x4 { geometry.cameraTransform }
    public var intrinsics: CameraIntrinsics { geometry.intrinsics }
    public var orientation: FrameOrientation { geometry.imageTransform.orientation }
    public var sensorSize: PixelSize { geometry.imageTransform.sensorSize }
    public var uploadSize: PixelSize { geometry.imageTransform.uploadSize }
    public var scale: Double { geometry.imageTransform.scale }

    /// Staleness check (09 §3.4) against the current session state.
    public func stalenessReason(currentEpoch: Int, now: TimeInterval, isLensActive: Bool) -> NotPlacedReason? {
        KeyframeStaleness.check(
            captureEpoch: epoch, trackingAtCapture: trackingState, capturedAtUptime: timestamp,
            currentEpoch: currentEpoch, now: now, isLensActive: isLensActive
        )
    }
}

/// The values for the `meta` part of `POST /v1/scans/{id}/frames` (07 §4.6), as plain Swift — LensFeature maps
/// them to the generated API type. `checkpointTypeHint` and `deviceLocation` are added by the caller.
public struct KeyframeFrameMeta: Sendable, Hashable {
    public let clientFrameId: UUID
    public let capturedAt: Date
    /// `up` / `right` / `down` / `left`.
    public let orientation: String
    public let imageWidth: Int
    public let imageHeight: Int
    public let sensorWidth: Int
    public let sensorHeight: Int
    /// Row-major 3×3.
    public let cameraIntrinsics: [Float]
    /// One of contracts `TRACKING_STATES`.
    public let trackingState: String
    public let hasSceneDepth: Bool
}

/// Result of capturing one keyframe.
public struct CapturedKeyframe: Sendable {
    /// Upright JPEG, long edge ≤ 1536 px, quality ≈ 0.8, no metadata.
    public let jpeg: Data
    public let meta: KeyframeFrameMeta
    public let context: KeyframeContext
}

/// Turns a `FrameSnapshot` into the upload JPEG + context off the main thread and keeps contexts for 60 s
/// (09 §3.2). The camera feed never waits on this actor.
public actor KeyframeCapture {
    public enum CaptureError: Error, Sendable { case encodingFailed }

    public static let thumbnailLongEdge = 320

    private let encoder = UprightJPEGEncoder()
    private let lifetime: TimeInterval
    private let uptime: @Sendable () -> TimeInterval
    private var contexts: [UUID: KeyframeContext] = [:]

    public init(
        lifetime: TimeInterval = SpatialKit.keyframeLifetime,
        uptime: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.lifetime = lifetime
        self.uptime = uptime
    }

    /// Orients, downscales and encodes the snapshot, and stores its context.
    public func process(_ snapshot: FrameSnapshot, frameId: UUID = UUID()) throws -> CapturedKeyframe {
        let transform = ImageTransform.forUpload(sensorSize: snapshot.sensorSize, orientation: snapshot.orientation)
        let jpeg: Data, thumbnail: Data
        do {
            let upright = try encoder.uprightImage(snapshot.image, orientation: snapshot.orientation, size: transform.uploadSize)
            jpeg = try UprightJPEGEncoder.jpegData(upright, quality: SpatialKit.keyframeJPEGQuality)
            let thumbSize = ImageTransform.forUpload(
                sensorSize: snapshot.sensorSize, orientation: snapshot.orientation, maxLongEdge: Self.thumbnailLongEdge
            ).uploadSize
            let thumb = try encoder.uprightImage(snapshot.image, orientation: snapshot.orientation, size: thumbSize)
            thumbnail = try UprightJPEGEncoder.jpegData(thumb, quality: 0.7)
        } catch {
            throw CaptureError.encodingFailed
        }

        let context = KeyframeContext(
            frameId: frameId,
            geometry: KeyframeGeometry(cameraTransform: snapshot.cameraTransform, intrinsics: snapshot.intrinsics, imageTransform: transform),
            epoch: snapshot.epoch,
            trackingState: snapshot.trackingState,
            timestamp: snapshot.timestamp,
            capturedAt: snapshot.capturedAt,
            depth: snapshot.depth,
            thumbnailJPEG: thumbnail
        )
        let meta = KeyframeFrameMeta(
            clientFrameId: frameId,
            capturedAt: snapshot.capturedAt,
            orientation: snapshot.orientation.rawValue,
            imageWidth: transform.uploadSize.width,
            imageHeight: transform.uploadSize.height,
            sensorWidth: snapshot.sensorSize.width,
            sensorHeight: snapshot.sensorSize.height,
            cameraIntrinsics: snapshot.intrinsics.rowMajor,
            trackingState: snapshot.trackingState.rawValue,
            hasSceneDepth: snapshot.depth != nil
        )
        purgeExpired()
        contexts[frameId] = context
        return CapturedKeyframe(jpeg: jpeg, meta: meta, context: context)
    }

    /// The stored context, or `nil` once it expired (60 s after the frame) or was discarded.
    public func context(for frameId: UUID) -> KeyframeContext? {
        purgeExpired()
        return contexts[frameId]
    }

    /// Discards a context after placement (or when its findings are done).
    public func discard(_ frameId: UUID) {
        contexts[frameId] = nil
    }

    /// Discards everything (leaving Lens, session reset).
    public func discardAll() {
        contexts.removeAll()
    }

    public var storedFrameIds: Set<UUID> {
        purgeExpired()
        return Set(contexts.keys)
    }

    private func purgeExpired() {
        let now = uptime()
        contexts = contexts.filter { now - $0.value.timestamp <= lifetime }
    }
}
