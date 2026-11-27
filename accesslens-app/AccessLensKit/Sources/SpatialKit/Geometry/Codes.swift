import Foundation

/// Rotation applied to `ARFrame.capturedImage` (sensor orientation, landscape) to get the uploaded upright image.
/// Same semantics as `CGImagePropertyOrientation`: the sensor image must be rotated by this amount to be upright.
/// Wire values match contracts `FRAME_ORIENTATIONS` (`FrameMeta.orientation`).
public enum FrameOrientation: String, Sendable, Hashable, CaseIterable, Codable {
    /// Interface `landscapeRight` (the sensor's native orientation): no rotation.
    case up
    /// Interface `portrait`: rotate 90° clockwise.
    case right
    /// Interface `landscapeLeft`: rotate 180°.
    case down
    /// Interface `portraitUpsideDown`: rotate 90° counter-clockwise.
    case left

    /// Whether the upright image swaps width and height relative to the sensor image.
    public var swapsAxes: Bool { self == .right || self == .left }
}

/// Device tier detected at runtime (09 §2). Wire values match contracts `DEVICE_TIERS`.
public enum DeviceTier: String, Sendable, Hashable, CaseIterable, Codable {
    /// Tier A — world tracking + scene depth (+ mesh when supported).
    case lidar
    /// Tier B — world tracking without scene depth.
    case ar
    /// Tier C / Simulator — no world anchoring.
    case photoOnly = "photo_only"

    public var supportsWorldTracking: Bool { self != .photoOnly }
}

/// ARKit tracking state as sent to the backend. Wire values match contracts `TRACKING_STATES`.
public enum TrackingStateCode: String, Sendable, Hashable, CaseIterable, Codable {
    case normal
    case limitedInitializing = "limited_initializing"
    case limitedExcessiveMotion = "limited_excessive_motion"
    case limitedInsufficientFeatures = "limited_insufficient_features"
    case limitedRelocalizing = "limited_relocalizing"
    case notAvailable = "not_available"

    public var isNormal: Bool { self == .normal }
    public var isLimited: Bool { rawValue.hasPrefix("limited_") }
}

/// How an anchor was placed (06 §4.5). Wire values match contracts `PLACEMENT_METHODS` (`map_pin` is not produced here).
public enum PlacementMethod: String, Sendable, Hashable, CaseIterable, Codable {
    case autoDepth = "auto_depth"
    case autoRaycast = "auto_raycast"
    case userTap = "user_tap"

    public var isAutomatic: Bool { self != .userTap }
}

/// Why a finding was not placed automatically (or a tap did not hit). Codes are for logs, evaluation (11 §5) and
/// for LensFeature to pick a user-facing string; they are not sent to the backend as an enum.
public enum NotPlacedReason: String, Sendable, Hashable, CaseIterable, Codable, Error {
    // Staleness (09 §3.4)
    case keyframeExpired = "keyframe_expired"
    case epochChanged = "epoch_changed"
    case trackingNotNormalAtCapture = "tracking_not_normal_at_capture"
    case responseTooLate = "response_too_late"
    case lensLeft = "lens_left"
    // Input
    case invalidRegion = "invalid_region"
    case arUnavailable = "ar_unavailable"
    // Aggregation and validation (09 §3.3 step 6)
    case tooFewHits = "too_few_hits"
    case spreadTooLarge = "spread_too_large"
    case distanceOutOfRange = "distance_out_of_range"
    case reprojectionOutsideBox = "reprojection_outside_box"
    // Tap-to-place / markers
    case noSurfaceHit = "no_surface_hit"
    case markerLimitReached = "marker_limit_reached"
}

/// Feature-type helpers. Feature types are the contracts `FEATURE_TYPES` strings (e.g. `stairs`).
public enum SpatialFeatureType {
    /// Floor-level features: the sampling grid is biased toward the lower half of the box (09 §3.3 step 2).
    public static let floorLevel: Set<String> = [
        "stairs", "step", "threshold", "curb_ramp", "raised_curb", "ramp", "surface",
    ]

    public static func isFloorLevel(_ featureType: String) -> Bool { floorLevel.contains(featureType) }

    /// Upright features that stand on the floor (doors, entrances, lifts…). On non-LiDAR devices their own faces are
    /// often not detected as planes; their floor contact (the bottom edge of the box) usually is (device run 2026-11-27).
    public static let upright: Set<String> = [
        "door", "entrance", "elevator", "platform_lift", "escalator", "accessible_restroom", "passage_narrowing",
        "obstruction", "seating", "handrail",
    ]

    public static func isUpright(_ featureType: String) -> Bool { upright.contains(featureType) }
}
