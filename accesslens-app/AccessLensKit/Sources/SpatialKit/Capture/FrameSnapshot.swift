import ARKit
import CoreVideo
import Foundation
import simd

/// A copy of everything SpatialKit needs from one `ARFrame`, made immediately on the delegate/main thread so the
/// frame itself is never retained (holding `ARFrame`s starves ARKit of buffers — 09 §3.2 step 2).
///
/// `@unchecked Sendable`: `image` is a private deep copy of `capturedImage` (not from ARKit's pool) that nothing
/// mutates after creation; every other stored property is a value type.
public struct FrameSnapshot: @unchecked Sendable {
    /// Deep copy of `ARFrame.capturedImage` (sensor orientation, biplanar YCbCr).
    public let image: CVPixelBuffer
    public let cameraTransform: simd_float4x4
    public let intrinsics: CameraIntrinsics
    public let sensorSize: PixelSize
    /// `ARFrame.timestamp` (system uptime seconds).
    public let timestamp: TimeInterval
    /// Wall-clock time of the frame (for `FrameMeta.capturedAt`).
    public let capturedAt: Date
    public let trackingState: TrackingStateCode
    public let epoch: Int
    public let orientation: FrameOrientation
    /// Tier A only: copied `sceneDepth` depth + confidence.
    public let depth: DepthSnapshot?

    public init(
        image: CVPixelBuffer,
        cameraTransform: simd_float4x4,
        intrinsics: CameraIntrinsics,
        sensorSize: PixelSize,
        timestamp: TimeInterval,
        capturedAt: Date,
        trackingState: TrackingStateCode,
        epoch: Int,
        orientation: FrameOrientation,
        depth: DepthSnapshot?
    ) {
        self.image = image
        self.cameraTransform = cameraTransform
        self.intrinsics = intrinsics
        self.sensorSize = sensorSize
        self.timestamp = timestamp
        self.capturedAt = capturedAt
        self.trackingState = trackingState
        self.epoch = epoch
        self.orientation = orientation
        self.depth = depth
    }

    /// Copies a frame. Call synchronously where the `ARFrame` is delivered and drop the frame right after.
    /// Returns `nil` only if the pixel buffer could not be copied (out of memory / unsupported format).
    public nonisolated static func copy(
        of frame: ARFrame,
        epoch: Int,
        orientation: FrameOrientation,
        includeDepth: Bool = true
    ) -> FrameSnapshot? {
        guard let image = PixelBufferCopy.deepCopy(frame.capturedImage) else { return nil }
        let resolution = frame.camera.imageResolution
        let uptimeNow = ProcessInfo.processInfo.systemUptime
        let capturedAt = Date().addingTimeInterval(min(0, frame.timestamp - uptimeNow))
        var depth: DepthSnapshot?
        if includeDepth, let scene = frame.sceneDepth {
            depth = DepthSnapshot.copy(depthMap: scene.depthMap, confidenceMap: scene.confidenceMap)
        }
        return FrameSnapshot(
            image: image,
            cameraTransform: frame.camera.transform,
            intrinsics: CameraIntrinsics(frame.camera.intrinsics),
            sensorSize: PixelSize(width: Int(resolution.width), height: Int(resolution.height)),
            timestamp: frame.timestamp,
            capturedAt: capturedAt,
            trackingState: TrackingStateCode(frame.camera.trackingState),
            epoch: epoch,
            orientation: orientation,
            depth: depth
        )
    }
}

extension TrackingStateCode {
    /// Maps ARKit's tracking state to the wire value.
    public init(_ state: ARCamera.TrackingState) {
        switch state {
        case .normal: self = .normal
        case .notAvailable: self = .notAvailable
        case .limited(let reason):
            switch reason {
            case .initializing: self = .limitedInitializing
            case .excessiveMotion: self = .limitedExcessiveMotion
            case .insufficientFeatures: self = .limitedInsufficientFeatures
            case .relocalizing: self = .limitedRelocalizing
            @unknown default: self = .limitedInsufficientFeatures
            }
        }
    }
}

extension DepthSnapshot {
    /// Copies a `kCVPixelFormatType_DepthFloat32` depth map and its `OneComponent8` confidence map.
    public static func copy(depthMap: CVPixelBuffer, confidenceMap: CVPixelBuffer?) -> DepthSnapshot? {
        guard CVPixelBufferGetPixelFormatType(depthMap) == kCVPixelFormatType_DepthFloat32,
              let depth: [Float] = PixelBufferCopy.copyPlane(depthMap) else { return nil }
        let size = PixelSize(width: CVPixelBufferGetWidth(depthMap), height: CVPixelBufferGetHeight(depthMap))
        var confidence: [UInt8]?
        if let confidenceMap,
           CVPixelBufferGetWidth(confidenceMap) == size.width, CVPixelBufferGetHeight(confidenceMap) == size.height,
           CVPixelBufferGetPixelFormatType(confidenceMap) == kCVPixelFormatType_OneComponent8 {
            confidence = PixelBufferCopy.copyPlane(confidenceMap)
        }
        return DepthSnapshot(size: size, depth: depth, confidence: confidence)
    }
}

/// CVPixelBuffer copying helpers.
enum PixelBufferCopy {
    /// A deep copy (new IOSurface-backed buffer, same format and size, all planes) so ARKit's pool buffer is released.
    static func deepCopy(_ source: CVPixelBuffer) -> CVPixelBuffer? {
        let width = CVPixelBufferGetWidth(source), height = CVPixelBufferGetHeight(source)
        let format = CVPixelBufferGetPixelFormatType(source)
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any]()]
        var copyOut: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height, format, attributes as CFDictionary, &copyOut) == kCVReturnSuccess,
              let copy = copyOut else { return nil }
        CVPixelBufferLockBaseAddress(source, .readOnly)
        CVPixelBufferLockBaseAddress(copy, [])
        defer {
            CVPixelBufferUnlockBaseAddress(copy, [])
            CVPixelBufferUnlockBaseAddress(source, .readOnly)
        }
        if CVPixelBufferIsPlanar(source) {
            let planes = CVPixelBufferGetPlaneCount(source)
            guard planes == CVPixelBufferGetPlaneCount(copy) else { return nil }
            for plane in 0..<planes {
                guard let src = CVPixelBufferGetBaseAddressOfPlane(source, plane),
                      let dst = CVPixelBufferGetBaseAddressOfPlane(copy, plane) else { return nil }
                copyRows(
                    src: src, srcStride: CVPixelBufferGetBytesPerRowOfPlane(source, plane),
                    dst: dst, dstStride: CVPixelBufferGetBytesPerRowOfPlane(copy, plane),
                    rows: CVPixelBufferGetHeightOfPlane(source, plane)
                )
            }
        } else {
            guard let src = CVPixelBufferGetBaseAddress(source), let dst = CVPixelBufferGetBaseAddress(copy) else { return nil }
            copyRows(
                src: src, srcStride: CVPixelBufferGetBytesPerRow(source),
                dst: dst, dstStride: CVPixelBufferGetBytesPerRow(copy),
                rows: height
            )
        }
        return copy
    }

    private static func copyRows(src: UnsafeRawPointer, srcStride: Int, dst: UnsafeMutableRawPointer, dstStride: Int, rows: Int) {
        if srcStride == dstStride {
            dst.copyMemory(from: src, byteCount: srcStride * rows)
        } else {
            let n = min(srcStride, dstStride)
            for r in 0..<rows { (dst + r * dstStride).copyMemory(from: src + r * srcStride, byteCount: n) }
        }
    }

    /// Copies a single-plane buffer of `T` elements (row padding removed) into a row-major array.
    static func copyPlane<T>(_ buffer: CVPixelBuffer) -> [T]? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        guard stride >= width * MemoryLayout<T>.stride else { return nil }
        var out = [T]()
        out.reserveCapacity(width * height)
        for r in 0..<height {
            let row = (base + r * stride).assumingMemoryBound(to: T.self)
            out.append(contentsOf: UnsafeBufferPointer(start: row, count: width))
        }
        return out
    }
}
