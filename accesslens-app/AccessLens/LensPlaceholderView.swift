import DesignSystem
import SwiftUI

/// Lens (live AR) arrives in Phase 02. No camera access is requested in Phase 01.
struct LensPlaceholderView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: String(localized: "Lens isn't available in this build yet"),
                message: String(localized: "Live camera analysis comes in the next build. You can browse places in Explore."),
                systemImage: "camera.viewfinder"
            )
            .navigationTitle("Lens")
            .background(Color.al.canvas)
        }
    }
}
