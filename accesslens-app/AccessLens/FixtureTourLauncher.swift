import Domain
import SwiftUI
import TourFeature

/// Debug-only entry for development and UI tests: launching with `-ALOpenFixtureTour YES` (together with
/// `-ALUseFixtureServices YES`) presents the labelled fixture tour full screen, without going through place detail.
/// `-ALOpenFixturePanorama YES` presents the labelled 360° fixture (two drawn TEST PATTERN panoramas, no photos);
/// add `-ALFixturePanoramaStop 2` to open it at its second stop.
/// Compiled out of Demo and Release builds.
private struct FixtureTourLauncher: ViewModifier {
    #if DEBUG
    @State private var isPresented = UserDefaults.standard.bool(forKey: "ALOpenFixtureTour")
    @State private var isPanoramaPresented = UserDefaults.standard.bool(forKey: "ALOpenFixturePanorama")
    #endif

    func body(content: Content) -> some View {
        #if DEBUG
        content.fullScreenCover(isPresented: $isPresented) {
            TourViewerView(tourID: FixtureTours.tourID)
        }
        .fullScreenCover(isPresented: $isPanoramaPresented) {
            // `-ALFixturePanoramaStop 2` opens the second stop first (exercises `initialNodeID`).
            let stop = UserDefaults.standard.integer(forKey: "ALFixturePanoramaStop")
            let nodes = FixtureTours.panoramaTestPattern.nodes
            TourViewerView(tour: FixtureTours.panoramaTestPattern, initialNodeID: nodes.indices.contains(stop - 1) ? nodes[stop - 1].id : nil)
        }
        #else
        content
        #endif
    }
}

extension View {
    func fixtureTourLauncher() -> some View {
        modifier(FixtureTourLauncher())
    }
}
