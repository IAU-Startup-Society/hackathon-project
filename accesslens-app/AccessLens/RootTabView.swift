import DesignSystem
import ExploreFeature
import SwiftUI

/// Three tabs for the hackathon build: Explore · Lens · Me (ADR-016, 04 §2).
struct RootTabView: View {
    enum Tab: Hashable { case explore, lens, me }

    let configuration: AppConfiguration
    let dataSource: AppDependencies.DataSource
    @State private var selection: Tab = .explore

    var body: some View {
        TabView(selection: $selection) {
            ExploreTab(dataSource: dataSource, onManageProfiles: { selection = .me })
                .tabItem { Label("Explore", systemImage: "map") }
                .tag(Tab.explore)
            LensTab()
                .tabItem { Label("Lens", systemImage: "camera.viewfinder") }
                .tag(Tab.lens)
            MeView(configuration: configuration, dataSource: dataSource)
                .tabItem { Label("Me", systemImage: "person.crop.circle") }
                .tag(Tab.me)
        }
        .tint(Color.al.brand)
    }
}
