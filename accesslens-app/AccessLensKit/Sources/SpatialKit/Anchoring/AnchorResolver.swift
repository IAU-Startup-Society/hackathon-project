import ARKit
import Foundation
import RealityKit
import simd

/// Device-side anchor resolution: keyframe-ray raycasts through `ARSession` (Tier B, and Tier A fallback), and
/// tap-to-place / "Place at centre" raycasts from the **current** frame (09 §3.3 steps 5 and 8).
@MainActor
public final class AnchorResolver {
    private weak var arView: ARView?

    init(arView: ARView?) {
        self.arView = arView
    }

    /// Region hint → world transform (staleness, depth, raycast, aggregation — see `RegionAnchoring.resolve`).
    func resolve(
        context: KeyframeContext,
        box: NormalizedBox,
        featureType: String,
        currentEpoch: Int,
        isLensActive: Bool,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> AnchorResolution {
        let session = arView?.session
        return RegionAnchoring.resolve(
            context: context, box: box, featureType: featureType,
            currentEpoch: currentEpoch, now: now, isLensActive: isLensActive,
            raycast: session.map { session in { ray in Self.raycast(session: session, ray: ray) } }
        )
    }

    /// Nearest hit of a keyframe ray: estimated plane first, then existing plane geometry.
    nonisolated static func raycast(session: ARSession, ray: WorldRay) -> SIMD3<Float>? {
        for target in [ARRaycastQuery.Target.estimatedPlane, .existingPlaneGeometry] {
            let query = ARRaycastQuery(origin: ray.origin, direction: ray.direction, allowing: target, alignment: .any)
            let nearest = session.raycast(query)
                .map(\.worldTransform.translation)
                .min { simd_distance($0, ray.origin) < simd_distance($1, ray.origin) }
            if let nearest { return nearest }
        }
        return nil
    }

    /// Tap-to-place: raycast from a point in `ARView` coordinates in the current frame.
    func resolveTap(at point: CGPoint) -> AnchorResolution {
        guard let arView else { return .notPlaced(.arUnavailable) }
        for target in [ARRaycastQuery.Target.estimatedPlane, .existingPlaneGeometry] {
            if let hit = arView.raycast(from: point, allowing: target, alignment: .any).first {
                return .placed(transform: SpatialMath.translation(hit.worldTransform.translation), method: .userTap)
            }
        }
        return .notPlaced(.noSurfaceHit)
    }

    /// "Place at centre": tap-to-place at the middle of the view.
    func resolveCentre() -> AnchorResolution {
        guard let arView else { return .notPlaced(.arUnavailable) }
        return resolveTap(at: CGPoint(x: arView.bounds.midX, y: arView.bounds.midY))
    }
}
