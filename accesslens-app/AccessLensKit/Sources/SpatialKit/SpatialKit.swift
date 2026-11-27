/// SpatialKit — AR session wrapper, keyframe capture and anchoring maths (Phase 02, docs 09 §2–§3).
///
/// Layers:
/// - `Geometry/`: pure, unit-tested maths (upright image ↔ sensor pixels, keyframe rays, projection, sampling,
///   aggregation, staleness, motion speed). No ARKit.
/// - `Capture/`: keyframe copy from `ARFrame` and the off-main-thread upright JPEG encoder (`KeyframeCapture`).
/// - `Session/`: `ARSessionController` (`@MainActor`, `@Observable`) and `ARViewContainer` for SwiftUI.
/// - `Anchoring/`: `AnchorResolver` (depth / raycast from the keyframe pose, tap-to-place) and `MarkerStore`.
/// - `Labels/`: `MarkerLabelProjector` (marker world position → view point, ~30 Hz).
///
/// Wire strings (`lidar`, `normal`, `auto_raycast`, …) match `@accesslens/contracts` (registry.ts, observations.ts).
public enum SpatialKit {
    public static let isImplemented = true
    /// Upper bound of the uploaded keyframe's long edge (contracts `KEYFRAME_MAX_LONG_EDGE_PX`).
    public static let keyframeMaxLongEdge = 1536
    /// JPEG quality of the uploaded keyframe (09 §3.2).
    public static let keyframeJPEGQuality = 0.8
    /// How long a `KeyframeContext` is kept for placement (09 §3.2, §3.4).
    public static let keyframeLifetime: Double = 60
}
