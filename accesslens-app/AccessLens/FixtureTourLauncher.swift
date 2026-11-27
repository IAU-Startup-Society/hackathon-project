import Domain
import SwiftUI
import TourFeature

/// Debug-only entry for development and UI tests: launching with `-ALOpenFixtureTour YES` (together with
/// `-ALUseFixtureServices YES`) presents the labelled fixture tour full screen, without going through place detail.
/// Compiled out of Demo and Release builds.
private struct FixtureTourLauncher: ViewModifier {
    #if DEBUG
    @State private var isPresented = UserDefaults.standard.bool(forKey: "ALOpenFixtureTour")
    #endif

    func body(content: Content) -> some View {
        #if DEBUG
        content.fullScreenCover(isPresented: $isPresented) {
            TourViewerView(tourID: FixtureTours.tourID)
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
