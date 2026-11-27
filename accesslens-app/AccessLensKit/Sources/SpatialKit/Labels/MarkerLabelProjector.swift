import CoreGraphics
import Foundation
import Observation
import RealityKit

/// Publishes where each marker's label belongs in the AR view (09 §3.5, P02-T14): `positions[markerId]` is a point
/// in `ARView` coordinates (the SwiftUI overlay must share the ARView's frame), or `nil` when the marker is behind
/// the camera or off-screen. Updated from the session's frame updates, throttled to about 30 Hz.
@MainActor
@Observable
public final class MarkerLabelProjector {
    /// Marker id → label point, `nil` when hidden.
    public private(set) var positions: [UUID: CGPoint?] = [:]
    /// Marker id → distance from the camera (m); labels beyond `LabelProjection.fadeDistance` should fade.
    public private(set) var distances: [UUID: Float] = [:]
    /// Extra margin (points) around the view inside which labels are still shown.
    @ObservationIgnored public var margin: CGFloat = 0

    @ObservationIgnored private var throttle = Throttle(hz: 30)

    init() {}

    /// Called by `ARSessionController` on every frame; does work at most ~30 times per second.
    func tick(time: TimeInterval, arView: ARView, markers: MarkerStore) {
        guard throttle.shouldFire(at: time) else { return }
        let worlds = markers.refreshPositions()
        let camera = arView.cameraTransform.matrix
        let cameraPosition = camera.translation
        markers.applyFade(cameraPosition: cameraPosition, positions: worlds)
        var newPositions: [UUID: CGPoint?] = [:]
        var newDistances: [UUID: Float] = [:]
        let bounds = arView.bounds
        for (id, world) in worlds {
            newPositions[id] = LabelProjection.viewPoint(
                world: world, cameraTransform: camera, bounds: bounds, margin: margin, project: { arView.project($0) }
            )
            newDistances[id] = simd_distance(world, cameraPosition)
        }
        if newPositions != positions { positions = newPositions }
        if newDistances != distances { distances = newDistances }
    }

    func clear() {
        positions = [:]
        distances = [:]
        throttle.reset()
    }
}
