import CaptureFeature
import Foundation
import LensFeature
import SwiftUI

/// The Lens tab: live AR / photo mode with the save-to-place flow. Features never import each other, so the app
/// target hands Lens the capture flow to present (05 §3.1).
struct LensTab: View {
    /// "View place" after a publish (P05-T02): the app switches to Explore and opens the place page.
    var onViewPlace: (UUID) -> Void = { _ in }
    /// Replaced after "View place" so the findings tray and the capture sheet (both presented by Lens) close
    /// before Explore shows the place; the published scan is finished, Lens starts a fresh one.
    @State private var session = UUID()

    var body: some View {
        LensScreen { draft, dismiss in
            CaptureFlowView(draft: draft, onClose: dismiss, onViewPlace: { id in
                dismiss()
                session = UUID()
                onViewPlace(id)
            })
        }
        .id(session)
    }
}
