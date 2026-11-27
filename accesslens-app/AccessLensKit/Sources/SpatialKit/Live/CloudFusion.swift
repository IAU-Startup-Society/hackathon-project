import Foundation
import simd

/// When to send a live frame to the cloud (docs/live-2/phases/phase-05). Pure: time and pose come in, a decision
/// comes out. At most one request in flight; minimum interval; scene-change gating; a periodic refresh; backoff after
/// failures and `Retry-After` after 429s.
public struct CloudScheduler: Sendable, Equatable {
    public var minInterval: TimeInterval = 3
    /// Even without a scene change, refresh after this long while something is visible.
    public var refreshInterval: TimeInterval = 9
    public var rotationThreshold = 12.0 * .pi / 180
    public var translationThresholdM: Float = 0.6

    public private(set) var inFlight: UUID?
    public private(set) var lastSentAt: TimeInterval?
    public private(set) var lastSentPose: simd_float4x4?
    public private(set) var lastSentTrackIDs: Set<Int> = []
    public private(set) var blockedUntil: TimeInterval = 0
    public private(set) var consecutiveFailures = 0

    public init() {}

    public enum Decision: Equatable, Sendable { case send, wait }

    public func decide(now: TimeInterval, pose: simd_float4x4, confirmedTrackIDs: Set<Int>) -> Decision {
        guard inFlight == nil, now >= blockedUntil else { return .wait }
        guard let last = lastSentAt, let lastPose = lastSentPose else { return .send }
        let age = now - last
        guard age >= minInterval else { return .wait }
        if age >= refreshInterval { return .send }
        if !confirmedTrackIDs.subtracting(lastSentTrackIDs).isEmpty { return .send }
        if OverlayProjection.rotationAngle(from: lastPose, to: pose) >= rotationThreshold { return .send }
        let d = simd_distance(SIMD3(lastPose.columns.3.x, lastPose.columns.3.y, lastPose.columns.3.z), SIMD3(pose.columns.3.x, pose.columns.3.y, pose.columns.3.z))
        return d >= translationThresholdM ? .send : .wait
    }

    public mutating func didSend(frameID: UUID, now: TimeInterval, pose: simd_float4x4, trackIDs: Set<Int>) {
        inFlight = frameID
        lastSentAt = now
        lastSentPose = pose
        lastSentTrackIDs = trackIDs
    }

    /// Returns whether the answer is for the request in flight (otherwise it is stale/out of order and must be dropped).
    public mutating func didSucceed(frameID: UUID) -> Bool {
        guard inFlight == frameID else { return false }
        inFlight = nil
        consecutiveFailures = 0
        return true
    }

    /// Failure: exponential backoff 5, 10, 20, 40, 60 s; a `Retry-After` wins when longer.
    public mutating func didFail(frameID: UUID, now: TimeInterval, retryAfter: TimeInterval?) {
        guard inFlight == frameID else { return }
        inFlight = nil
        consecutiveFailures += 1
        let backoff = min(60, 5 * pow(2, Double(consecutiveFailures - 1)))
        blockedUntil = now + max(backoff, retryAfter ?? 0)
    }

    /// Leaving Lens / new AR session: forget everything (late answers are then rejected by `didSucceed`).
    public mutating func reset() {
        self = CloudScheduler()
    }
}

/// What the pipeline remembers about a frame it sent, to associate the answer with *current* tracks without
/// painting an old box on a new image.
public struct CloudFrameSnapshot: Sendable, Equatable {
    public let frame: LiveFrameContext
    /// Track id → upright box at that frame.
    public let trackBoxes: [Int: UprightRect]
    public let sentAt: TimeInterval
}

/// A cloud observation that matched no live track: listed, and drawn only as a dashed, labelled *approximate*
/// rectangle while the camera has barely turned since the frame (otherwise not drawn).
public struct CloudOnlyObservation: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let observation: CloudObservationCode
    public let box: UprightRect?
    public let frame: LiveFrameContext
    public let receivedAt: TimeInterval
}

/// Coded cloud observation (SpatialKit copy of the wire codes; no Domain dependency in the fusion logic).
public struct CloudObservationCode: Sendable, Equatable {
    public var trackRef: String?
    public var category: String
    public var kind: String
    public var box: [Double]?
    public var pathRelation: String
    public var impact: String

    public init(trackRef: String?, category: String, kind: String, box: [Double]?, pathRelation: String, impact: String) {
        self.trackRef = trackRef
        self.category = category
        self.kind = kind
        self.box = box
        self.pathRelation = pathRelation
        self.impact = impact
    }
}

public enum CloudFusion {
    /// Answers older than this are dropped entirely: the scene has moved on.
    public static let maxResultAge: TimeInterval = 6
    public static let minMatchIoU = 0.25

    public struct Outcome: Sendable, Equatable {
        public var hints: [Int: SemanticHint]
        public var unmatched: [CloudObservationCode]
    }

    /// Associates cloud observations with tracks that existed in the sent frame **and still exist now**: first by
    /// `trackRef`, then by box IoU against the track's box *at that frame*. Never removes a local track because the cloud
    /// omitted it.
    public static func associate(
        _ observations: [CloudObservationCode], snapshot: CloudFrameSnapshot, liveTrackIDs: Set<Int>,
        now: TimeInterval, isFixture: Bool
    ) -> Outcome? {
        guard now - snapshot.sentAt <= maxResultAge else { return nil }
        var hints: [Int: SemanticHint] = [:]
        var unmatched: [CloudObservationCode] = []
        var used = Set<Int>()
        func hint(_ o: CloudObservationCode) -> SemanticHint {
            SemanticHint(
                category: o.category,
                pathRelation: SemanticHint.PathRelation(rawValue: o.pathRelation) ?? .unclear,
                impact: SemanticHint.Impact(rawValue: o.impact) ?? .unclear,
                receivedAt: now, isFixture: isFixture
            )
        }
        for o in observations {
            if let ref = o.trackRef, ref.hasPrefix("t"), let id = Int(ref.dropFirst()),
               snapshot.trackBoxes[id] != nil, liveTrackIDs.contains(id), !used.contains(id) {
                hints[id] = hint(o); used.insert(id)
                continue
            }
            if let b = o.box.flatMap(UprightRect.init) {
                let best = snapshot.trackBoxes
                    .filter { liveTrackIDs.contains($0.key) && !used.contains($0.key) }
                    .map { ($0.key, $0.value.iou(b)) }
                    .max { $0.1 < $1.1 }
                if let (id, iou) = best, iou >= minMatchIoU {
                    hints[id] = hint(o); used.insert(id)
                    continue
                }
            }
            unmatched.append(o)
        }
        return Outcome(hints: hints, unmatched: unmatched)
    }
}
