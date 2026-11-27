import RealityKit
import SwiftUI

/// Hosts the controller's `ARView` in SwiftUI. Overlays (marker labels, tap targets) placed on top with the same
/// frame share the ARView's coordinate space, so `MarkerLabelProjector.positions` and `placeByTap(at:)` points can
/// be used directly (e.g. from `SpatialTapGesture(coordinateSpace: .local)` on the container).
public struct ARViewContainer: UIViewRepresentable {
    private let controller: ARSessionController

    public init(controller: ARSessionController) {
        self.controller = controller
    }

    public func makeUIView(context: Context) -> ARView {
        controller.arView
    }

    public func updateUIView(_ uiView: ARView, context: Context) {}
}
