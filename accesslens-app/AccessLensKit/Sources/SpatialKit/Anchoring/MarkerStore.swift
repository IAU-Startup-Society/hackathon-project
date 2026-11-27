import ARKit
import Foundation
import Observation
import RealityKit
import UIKit

/// Session-local markers: one `ARAnchor` (named with the first observation's UUID) plus a small RealityKit
/// sphere attached through `AnchorEntity(anchor:)` per marker (09 §3.3 step 7, §3.5). Dedupe and limits come
/// from `MarkerRegistry`. Owned by `ARSessionController`.
@MainActor
@Observable
public final class MarkerStore {
    public private(set) var registry = MarkerRegistry()
    public var markers: [Marker] { registry.markers }

    @ObservationIgnored private weak var arView: ARView?
    @ObservationIgnored private var anchors: [UUID: ARAnchor] = [:]
    @ObservationIgnored private var entities: [UUID: AnchorEntity] = [:]
    @ObservationIgnored private var faded: Set<UUID> = []

    /// Marker radius in metres: small and unobtrusive, but visible.
    public static let markerRadius: Float = 0.025

    init(arView: ARView?) {
        self.arView = arView
    }

    public func marker(forObservation observationId: UUID) -> Marker? { registry.marker(containing: observationId) }

    /// Adds (or merges) a marker for a placed observation and anchors it in the session.
    func add(observationId: UUID, featureType: String, transform: simd_float4x4, method: PlacementMethod) -> Result<MarkerOutcome, NotPlacedReason> {
        let (outcome, emptied) = registry.insert(
            observationId: observationId, featureType: featureType, position: transform.translation, method: method
        )
        if let emptied { detach(markerId: emptied) }
        if case .success(.added(let markerId)) = outcome {
            attach(markerId: markerId, name: observationId.uuidString, transform: transform)
        }
        return outcome
    }

    /// Removes an observation (rejected finding); the marker goes when no observation is left on it.
    public func remove(observationId: UUID) {
        if let emptied = registry.remove(observationId: observationId) { detach(markerId: emptied) }
    }

    public func removeAll() {
        for id in Array(entities.keys) { detach(markerId: id) }
        registry.removeAll()
    }

    /// Forgets markers without touching the session (after a reset with `.removeExistingAnchors`).
    func forgetAll() {
        for entity in entities.values { entity.removeFromParent() }
        anchors.removeAll()
        entities.removeAll()
        faded.removeAll()
        registry.removeAll()
    }

    /// Current world positions (ARKit refines anchors over time), also written back for dedupe.
    func refreshPositions() -> [UUID: SIMD3<Float>] {
        var out: [UUID: SIMD3<Float>] = [:]
        for (id, entity) in entities {
            let p = entity.position(relativeTo: nil)
            out[id] = p
            if let old = registry.marker(id: id)?.position, simd_distance(old, p) > 0.01 {
                registry.updatePosition(markerId: id, to: p)
            }
        }
        return out
    }

    /// Fades markers more than `LabelProjection.fadeDistance` from the camera.
    func applyFade(cameraPosition: SIMD3<Float>, positions: [UUID: SIMD3<Float>]) {
        for (id, p) in positions {
            let far = simd_distance(p, cameraPosition) > LabelProjection.fadeDistance
            guard far != faded.contains(id), let entity = entities[id] else { continue }
            entity.components.set(OpacityComponent(opacity: far ? 0.3 : 1))
            if far { faded.insert(id) } else { faded.remove(id) }
        }
    }

    // MARK: RealityKit

    private func attach(markerId: UUID, name: String, transform: simd_float4x4) {
        guard let arView else { return }
        let anchor = ARAnchor(name: name, transform: transform)
        arView.session.add(anchor: anchor)
        let anchorEntity = AnchorEntity(anchor: anchor)
        anchorEntity.addChild(Self.makeMarkerEntity())
        arView.scene.addAnchor(anchorEntity)
        anchors[markerId] = anchor
        entities[markerId] = anchorEntity
    }

    private func detach(markerId: UUID) {
        if let entity = entities.removeValue(forKey: markerId) { entity.removeFromParent() }
        if let anchor = anchors.removeValue(forKey: markerId) { arView?.session.remove(anchor: anchor) }
        faded.remove(markerId)
    }

    private static func makeMarkerEntity() -> ModelEntity {
        var core = UnlitMaterial(color: UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1))
        core.blending = .transparent(opacity: 0.9)
        let sphere = ModelEntity(mesh: .generateSphere(radius: markerRadius), materials: [core])
        // Thin halo disc so the marker reads against bright and dark backgrounds.
        var halo = UnlitMaterial(color: .white)
        halo.blending = .transparent(opacity: 0.35)
        let disc = ModelEntity(mesh: .generateCylinder(height: 0.002, radius: markerRadius * 2), materials: [halo])
        sphere.addChild(disc)
        sphere.name = "SpatialKit.marker"
        return sphere
    }
}
