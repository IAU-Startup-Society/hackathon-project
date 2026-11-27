import Foundation
import simd

/// Rules that refuse automatic placement for a stale keyframe (09 §3.4). Times are `ProcessInfo.systemUptime`
/// seconds, the clock `ARFrame.timestamp` uses.
public enum KeyframeStaleness {
    /// Returns the first reason automatic placement must be skipped, or `nil` when it may proceed.
    public static func check(
        captureEpoch: Int,
        trackingAtCapture: TrackingStateCode,
        capturedAtUptime: TimeInterval,
        currentEpoch: Int,
        now: TimeInterval,
        isLensActive: Bool,
        maximumAge: TimeInterval = SpatialKit.keyframeLifetime
    ) -> NotPlacedReason? {
        if !isLensActive { return .lensLeft }
        if captureEpoch != currentEpoch { return .epochChanged }
        if !trackingAtCapture.isNormal { return .trackingNotNormalAtCapture }
        if now - capturedAtUptime > maximumAge { return .responseTooLate }
        return nil
    }
}

/// Session epoch bookkeeping (09 §3.1): increments on reset, interruption and on *entering* `limited(.relocalizing)`.
public struct SessionEpochTracker: Sendable, Hashable {
    public private(set) var epoch: Int = 0
    private var lastTracking: TrackingStateCode?

    public init() {}

    public mutating func sessionWasReset() { epoch += 1 }
    public mutating func sessionWasInterrupted() { epoch += 1 }

    /// Feed every tracking-state change; returns `true` if the epoch was incremented.
    @discardableResult
    public mutating func trackingChanged(to state: TrackingStateCode) -> Bool {
        defer { lastTracking = state }
        if state == .limitedRelocalizing, lastTracking != .limitedRelocalizing {
            epoch += 1
            return true
        }
        return false
    }
}

/// Translational-speed estimate for the "Stop moving while scanning" rule (09 §3.7): speed over a short sliding
/// window; `isMovingTooFast` turns on after the speed stayed above `threshold` for `sustainFor` seconds and off
/// after it stayed below for `releaseAfter` seconds.
public struct MotionSpeedEstimator: Sendable {
    public var threshold: Float
    public var sustainFor: TimeInterval
    public var releaseAfter: TimeInterval
    public var window: TimeInterval

    public private(set) var speed: Float = 0
    public private(set) var isMovingTooFast = false

    private var samples: [(time: TimeInterval, position: SIMD3<Float>)] = []
    private var aboveSince: TimeInterval?
    private var belowSince: TimeInterval?

    public init(threshold: Float = 0.8, sustainFor: TimeInterval = 2, releaseAfter: TimeInterval = 1, window: TimeInterval = 0.5) {
        self.threshold = threshold
        self.sustainFor = sustainFor
        self.releaseAfter = releaseAfter
        self.window = window
    }

    public mutating func reset() {
        samples.removeAll()
        speed = 0
        isMovingTooFast = false
        aboveSince = nil
        belowSince = nil
    }

    /// Adds a camera position at `time` (seconds). Returns `true` when `isMovingTooFast` changed.
    @discardableResult
    public mutating func add(position: SIMD3<Float>, at time: TimeInterval) -> Bool {
        if let last = samples.last, time <= last.time { return false }
        samples.append((time, position))
        while let first = samples.first, time - first.time > window, samples.count > 2 { samples.removeFirst() }
        guard let first = samples.first, time - first.time > 0.05 else { return false }
        speed = simd_distance(position, first.position) / Float(time - first.time)

        let before = isMovingTooFast
        if speed > threshold {
            belowSince = nil
            if aboveSince == nil { aboveSince = time }
            if let since = aboveSince, time - since >= sustainFor { isMovingTooFast = true }
        } else {
            aboveSince = nil
            if belowSince == nil { belowSince = time }
            if let since = belowSince, time - since >= releaseAfter { isMovingTooFast = false }
        }
        return before != isMovingTooFast
    }
}
