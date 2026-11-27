import Foundation
import simd

/// One tracked object across frames (session-local id). Holds only the **latest** mask: older masks are never
/// painted on newer frames; the overlay compensates camera rotation between the mask's frame and the display.
public struct LiveTrack: Sendable, Equatable, Identifiable {
    public let id: Int
    public var objectClass: LiveObjectClass
    public var label: String
    public var instance: SegmentedInstance
    /// Frame the current mask belongs to.
    public var frame: LiveFrameContext
    /// Smoothed box (upright-normalised) for labels; masks are not smoothed (they come from the model).
    public var smoothedRect: UprightRect
    public var hits: Int
    public var consecutiveMisses: Int
    public var firstSeen: TimeInterval
    public var lastSeen: TimeInterval
    public var ground: GroundRelation?
    public var semantic: SemanticHint?
    public var assessment: Assessment?
    /// Smoothed floor contact in world space (re-projected to the current camera each frame).
    public var groundPoints: GroundTrackPoints?
    /// Hysteresis on the displayed assessment.
    public var filter = AssessmentFilter()
    /// How many times the displayed state changed (stability metric).
    public var stateChanges = 0

    /// "t12" — the reference sent to the cloud.
    public var ref: String { "t\(id)" }
}

/// Greedy mask/box-overlap tracker with motion prediction and explicit expiry (docs/live-2/phases/phase-02 §Tracking).
public struct ObjectTracker: Sendable {
    public var minIoU = 0.15
    /// Hits before a track is shown as solid (filters single-frame flicker).
    public var confirmHits = 2
    /// A track not matched for this many inference frames, or not seen for `maxAge` seconds, is removed.
    public var maxMisses = 3
    public var maxAge: TimeInterval = 0.9
    /// Rect smoothing factor (new = α·measured + (1−α)·old).
    public var alpha = 0.6

    public private(set) var tracks: [LiveTrack] = []
    private var nextID = 1

    public init() {}

    /// Classes that may be matched to each other (the model can flip between close labels across frames).
    static func compatible(_ a: LiveObjectClass, _ b: LiveObjectClass) -> Bool {
        if a == b || a == .unknownObject || b == .unknownObject { return true }
        let furniture: Set<LiveObjectClass> = [.chair, .sofa, .bench, .table]
        let carried: Set<LiveObjectClass> = [.bag, .luggage, .box]
        return (furniture.contains(a) && furniture.contains(b)) || (carried.contains(a) && carried.contains(b))
    }

    /// Updates with one frame's instances. `predict` maps an upright point of the previous inference frame to where it
    /// should be now (camera-rotation compensation); identity if unknown.
    @discardableResult
    public mutating func update(
        instances: [SegmentedInstance], frame: LiveFrameContext,
        predict: (UprightPoint) -> UprightPoint = { $0 }
    ) -> [LiveTrack] {
        let now = frame.timestamp
        // Session change: nothing carries over.
        if let first = tracks.first, first.frame.sessionID != frame.sessionID { tracks.removeAll() }

        // Predicted boxes of existing tracks in the new frame.
        let predicted: [UprightRect] = tracks.map { t in
            let a = predict(UprightPoint(t.smoothedRect.x0, t.smoothedRect.y0))
            let b = predict(UprightPoint(t.smoothedRect.x1, t.smoothedRect.y1))
            return UprightRect(x0: a.x, y0: a.y, x1: b.x, y1: b.y)
        }
        let shift: [UprightPoint] = tracks.indices.map { predicted[$0].center - tracks[$0].smoothedRect.center }

        // Candidate pairs by score.
        var pairs: [(score: Double, t: Int, i: Int)] = []
        for (ti, t) in tracks.enumerated() {
            for (ii, inst) in instances.enumerated() where Self.compatible(t.objectClass, inst.objectClass) {
                let box = predicted[ti].iou(inst.rect)
                guard box > 0.02 else { continue }
                // Mask IoU after shifting the old mask's box by the predicted motion is approximated by box IoU when
                // the motion is large; when small, use the pixel IoU.
                let small = abs(shift[ti].x) < 0.02 && abs(shift[ti].y) < 0.02
                let score = small ? max(t.instance.mask.iou(inst.mask), box * 0.9) : box
                if score >= minIoU { pairs.append((score + (t.objectClass == inst.objectClass ? 0.05 : 0), ti, ii)) }
            }
        }
        pairs.sort { $0.score > $1.score }
        var usedT = Set<Int>(), usedI = Set<Int>()
        for p in pairs where !usedT.contains(p.t) && !usedI.contains(p.i) {
            usedT.insert(p.t); usedI.insert(p.i)
            var t = tracks[p.t]
            let inst = instances[p.i]
            t.instance = inst
            t.frame = frame
            if inst.objectClass != .unknownObject { t.objectClass = inst.objectClass; t.label = inst.label }
            let r = inst.rect, o = predicted[p.t]
            t.smoothedRect = UprightRect(
                x0: alpha * r.x0 + (1 - alpha) * o.x0, y0: alpha * r.y0 + (1 - alpha) * o.y0,
                x1: alpha * r.x1 + (1 - alpha) * o.x1, y1: alpha * r.y1 + (1 - alpha) * o.y1
            )
            t.hits += 1
            t.consecutiveMisses = 0
            t.lastSeen = now
            tracks[p.t] = t
        }
        // Misses and expiry. Tracks whose predicted box left the image are dropped at once (left the field of view).
        var kept: [LiveTrack] = []
        for (ti, var t) in tracks.enumerated() {
            if !usedT.contains(ti) {
                t.consecutiveMisses += 1
                t.smoothedRect = predicted[ti]
                let p = predicted[ti]
                let outOfView = p.x1 < 0 || p.x0 > 1 || p.y1 < 0 || p.y0 > 1
                if outOfView || t.consecutiveMisses >= maxMisses || now - t.lastSeen > maxAge { continue }
            }
            kept.append(t)
        }
        // New tracks.
        for (ii, inst) in instances.enumerated() where !usedI.contains(ii) {
            kept.append(LiveTrack(
                id: nextID, objectClass: inst.objectClass, label: inst.label, instance: inst, frame: frame,
                smoothedRect: inst.rect, hits: 1, consecutiveMisses: 0, firstSeen: now, lastSeen: now
            ))
            nextID += 1
        }
        tracks = kept
        return tracks
    }

    public func isConfirmed(_ t: LiveTrack) -> Bool { t.hits >= confirmHits }

    /// A track is drawn only while its mask is current: matched in the latest inference frame.
    public func isVisible(_ t: LiveTrack) -> Bool { t.consecutiveMisses == 0 && isConfirmed(t) }

    public mutating func setGround(_ g: GroundRelation?, for id: Int) {
        if let i = tracks.firstIndex(where: { $0.id == id }) { tracks[i].ground = g }
    }

    /// Merges a new floor measurement (nil = raycast missed) into the track's smoothed world points.
    public mutating func setGroundPoints(_ g: GroundTrackPoints?, for id: Int) {
        if let i = tracks.firstIndex(where: { $0.id == id }) {
            tracks[i].groundPoints = GroundTrackPoints.merge(old: tracks[i].groundPoints, new: g)
        }
    }

    /// Runs the raw assessment through the track's hysteresis filter; `immediate` (profile change) bypasses it.
    public mutating func filteredAssessment(_ a: Assessment, for id: Int, immediate: Bool) -> Assessment {
        guard let i = tracks.firstIndex(where: { $0.id == id }) else { return a }
        if immediate { tracks[i].filter.reset() }
        let before = tracks[i].filter.shown?.state
        let shown = tracks[i].filter.update(a)
        if let before, before != shown.state { tracks[i].stateChanges += 1 }
        tracks[i].assessment = shown
        return shown
    }

    public mutating func setSemantic(_ s: SemanticHint?, for id: Int) {
        if let i = tracks.firstIndex(where: { $0.id == id }) { tracks[i].semantic = s }
    }

    public mutating func setAssessment(_ a: Assessment?, for id: Int) {
        if let i = tracks.firstIndex(where: { $0.id == id }) { tracks[i].assessment = a }
    }

    public mutating func reset() {
        tracks.removeAll()
    }
}

extension LiveTrack {
    /// A one-frame, unconfirmed track around an instance (photo mode / still images): no session, no pose.
    public static func make(instance: SegmentedInstance) -> LiveTrack {
        let frame = LiveFrameContext(
            sessionID: UUID(), timestamp: 0, orientation: .up, sensorSize: PixelSize(width: instance.mask.mapWidth, height: instance.mask.mapHeight),
            intrinsics: CameraIntrinsics(fx: 1, fy: 1, cx: 0, cy: 0), cameraTransform: matrix_identity_float4x4,
            trackingState: .notAvailable, hasSceneDepth: false
        )
        return LiveTrack(
            id: 0, objectClass: instance.objectClass, label: instance.label, instance: instance, frame: frame,
            smoothedRect: instance.rect, hits: 1, consecutiveMisses: 0, firstSeen: 0, lastSeen: 0
        )
    }
}
