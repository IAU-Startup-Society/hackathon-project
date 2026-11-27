import Foundation
import simd

// Live 2.0 stabilisation and pacing helpers (docs/live-2/phases/phase-02, -03). Pure and unit-tested.

/// Hysteresis on the *displayed* assessment: a new state is shown only after it was computed on `required`
/// consecutive inference frames, so a highlight does not flicker between red/amber/hidden while the camera moves.
/// While the state is unchanged, the newest assessment (distances, reasons) is shown at once.
public struct AssessmentFilter: Sendable, Equatable {
    public var required = 2
    public private(set) var shown: Assessment?
    private var pending: AssessmentState?
    private var count = 0

    public init(required: Int = 2) {
        self.required = required
    }

    public mutating func update(_ new: Assessment) -> Assessment {
        guard let current = shown else {
            shown = new
            return new
        }
        if new.state == current.state {
            pending = nil
            count = 0
            shown = new
            return new
        }
        if new.state == pending { count += 1 } else { pending = new.state; count = 1 }
        if count >= required {
            shown = new
            pending = nil
            count = 0
            return new
        }
        return current
    }

    /// Profile change or reset: show the next assessment immediately.
    public mutating func reset() {
        shown = nil
        pending = nil
        count = 0
    }
}

/// Floor contact points of one track in **world** space, smoothed over frames. The ground relation is recomputed
/// from these against the *current* camera, so it stays right while the person turns or walks.
public struct GroundTrackPoints: Sendable, Equatable {
    public var left: SIMD3<Float>
    public var right: SIMD3<Float>
    public var quality: GeometryQuality
    /// Inference frames since the last raycast hit.
    public var misses = 0

    public init(left: SIMD3<Float>, right: SIMD3<Float>, quality: GeometryQuality) {
        self.left = left
        self.right = right
        self.quality = quality
    }

    /// A new measurement: blended with the previous one when close (static object, raycast noise), replaced when it
    /// jumped (object moved) or when the quality improved (estimated → measured plane).
    public static func merge(old: GroundTrackPoints?, new: GroundTrackPoints?, alpha: Float = 0.5, jumpM: Float = 0.4, maxMisses: Int = 2) -> GroundTrackPoints? {
        guard let new else {
            guard var o = old else { return nil }
            o.misses += 1
            return o.misses > maxMisses ? nil : o
        }
        guard let o = old, o.quality == new.quality,
              simd_distance(o.left, new.left) < jumpM, simd_distance(o.right, new.right) < jumpM else { return new }
        var m = new
        m.left = o.left + (new.left - o.left) * alpha
        m.right = o.right + (new.right - o.right) * alpha
        return m
    }

    public func relation(cameraTransform: simd_float4x4) -> GroundRelation? {
        GroundRelation.make(worldPoints: [left, right], cameraTransform: cameraTransform, quality: quality)
    }
}

/// Measures the AR camera frame rate from frame timestamps (the overlay renders on every AR frame, so this is also
/// the overlay update rate) and counts late frames.
public struct FrameRateMeter: Sendable, Equatable {
    private var stamps: [TimeInterval] = []
    public private(set) var lateFrames = 0
    public private(set) var frames = 0
    public var window: TimeInterval = 2

    public init() {}

    public mutating func add(_ t: TimeInterval) {
        if let last = stamps.last, t - last > 1.5 / 60 { lateFrames += 1 }
        stamps.append(t)
        frames += 1
        stamps.removeAll { t - $0 > window }
    }

    public var fps: Double {
        guard stamps.count > 1, let a = stamps.first, let b = stamps.last, b > a else { return 0 }
        return Double(stamps.count - 1) / (b - a)
    }
}

/// Paces local inference: as fast as the target allows while the camera keeps its frame rate and the phone stays
/// cool. The interval grows when the camera drops below `lowFPS` or the phone heats up, and shrinks again slowly.
public struct AdaptiveInferenceRate: Sendable, Equatable {
    public var minInterval: TimeInterval = 1.0 / 12
    public var maxInterval: TimeInterval = 1.0
    public var lowFPS = 45.0
    public var goodFPS = 55.0
    public private(set) var interval: TimeInterval = 1.0 / 12

    public init() {}

    public enum Heat: Sendable { case nominal, fair, serious, critical }

    /// Call about once per second. Returns the interval to use.
    @discardableResult
    public mutating func update(cameraFPS: Double, inferenceMs: Double, heat: Heat) -> TimeInterval {
        let floor: TimeInterval
        switch heat {
        case .nominal: floor = minInterval
        case .fair: floor = max(minInterval, 1.0 / 8)
        case .serious: floor = max(minInterval, 0.5)
        case .critical: floor = maxInterval
        }
        if cameraFPS > 0 && cameraFPS < lowFPS {
            interval = min(maxInterval, interval * 1.25)
        } else if cameraFPS >= goodFPS {
            interval = max(floor, interval * 0.9)
        }
        // Never ask for a new frame much faster than the model can return one (one in flight anyway).
        interval = max(interval, floor, min(maxInterval, inferenceMs / 1000 * 1.05))
        return interval
    }
}

/// Small percentile helper for the metrics recorder.
public enum Percentile {
    public static func of(_ values: [Double], _ p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        let idx = min(s.count - 1, max(0, Int((p * Double(s.count - 1)).rounded())))
        return s[idx]
    }
}
