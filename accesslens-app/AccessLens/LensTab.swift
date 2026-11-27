import CaptureFeature
import LensFeature
import SwiftUI

/// The Lens tab: live AR / photo mode with the save-to-place flow. Features never import each other, so the app
/// target hands Lens the capture flow to present (05 §3.1).
struct LensTab: View {
    var body: some View {
        LensScreen { draft, dismiss in
            CaptureFlowView(draft: draft, onClose: dismiss)
        }
    }
}
