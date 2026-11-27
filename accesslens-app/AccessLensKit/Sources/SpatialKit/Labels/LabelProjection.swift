import CoreGraphics
import Foundation
import simd

/// Pure helpers for positioning SwiftUI labels over markers (09 §3.5).
public enum LabelProjection {
    /// Distance beyond which markers and labels fade (09 §3.5).
    public static let fadeDistance: Float = 10

    /// View point for a world position, or `nil` when it is behind the camera (camera-space z ≥ 0) or the projected
    /// point is outside `bounds` grown by `margin` points.
    /// - Parameter project: world point → view point (`ARView.project`).
    public static func viewPoint(
        world: SIMD3<Float>,
        cameraTransform: simd_float4x4,
        bounds: CGRect,
        margin: CGFloat = 0,
        project: (SIMD3<Float>) -> CGPoint?
    ) -> CGPoint? {
        let camera = SpatialMath.cameraSpace(worldPoint: world, cameraTransform: cameraTransform)
        guard camera.z < 0, let point = project(world) else { return nil }
        guard point.x.isFinite, point.y.isFinite, bounds.insetBy(dx: -margin, dy: -margin).contains(point) else { return nil }
        return point
    }
}

/// Lets an action run at most once per `interval` (seconds) of a caller-supplied clock.
public struct Throttle: Sendable {
    public var interval: TimeInterval
    private var last: TimeInterval?

    public init(hz: Double) { interval = 1 / hz }

    /// Returns `true` (and records `time`) when at least `interval` has passed since the last accepted call.
    public mutating func shouldFire(at time: TimeInterval) -> Bool {
        // Small tolerance so a 60 Hz frame clock fires every second frame at 30 Hz despite jitter.
        if let last, time - last < interval * 0.9 { return false }
        last = time
        return true
    }

    public mutating func reset() { last = nil }
}
