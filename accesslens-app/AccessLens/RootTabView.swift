import DesignSystem
import ExploreFeature
import Foundation
import SwiftUI

/// Three tabs for the hackathon build: Explore · Lens · Me (ADR-016, 04 §2).
struct RootTabView: View {
    enum Tab: Hashable { case explore, lens, me }

    let configuration: AppConfiguration
    let dataSource: AppDependencies.DataSource
    @State private var selection: Tab = .explore
    /// Place page requested from another tab (capture "View place" → Explore, P05-T02).
    @State private var placeToOpen: UUID?

    var body: some View {
        TabView(selection: $selection) {
            ExploreTab(dataSource: dataSource, onManageProfiles: { selection = .me }, openPlace: $placeToOpen)
                .tabItem { Label("Explore", systemImage: "map") }
                .tag(Tab.explore)
            LensTab(onViewPlace: { id in
                selection = .explore
                placeToOpen = id
            })
                .tabItem { Label("Lens", systemImage: "camera.viewfinder") }
                .tag(Tab.lens)
            MeView(configuration: configuration, dataSource: dataSource)
                .tabItem { Label("Me", systemImage: "person.crop.circle") }
                .tag(Tab.me)
        }
        // Charcoal (light) / lime (dark) everywhere; lime on Lens, where the tab bar floats over the dark camera and a
        // charcoal selected item would disappear (screenshot review, en-19).
        .tint(selection == .lens ? Color.al.accent : Color.al.brand)
    }
}
