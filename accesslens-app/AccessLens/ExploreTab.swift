import APIClient
import DesignSystem
import Domain
import ExploreFeature
import PlaceFeature
import ProfileFeature
import SwiftUI
import TourFeature

/// Explore tab wiring (Phase 03): the map/list, the place page with the tour entry in its extra-sections slot, and
/// the "For: Me" profile chip. Features never import each other; this file composes them.
struct ExploreTab: View {
    let dataSource: AppDependencies.DataSource
    /// Opens profile management (the Me tab).
    let onManageProfiles: () -> Void
    /// A place to show from another tab (capture "View place", P05-T02); Explore resets it to `nil`.
    var openPlace: Binding<UUID?> = .constant(nil)
    @Environment(ProfilesModel.self) private var profiles

    var body: some View {
        ExploreView(
            // Fixture runs (UI tests, builds without an API URL) do not ask for location.
            locationEnabled: dataSource == .live,
            profileChip: AnyView(chip),
            openPlace: openPlace,
            placeDestination: { id in
                AnyView(PlaceDetailView(placeID: id, profileChip: AnyView(chip)) {
                    TourEntryView(placeID: id)
                })
            }
        )
    }

    private var chip: some View {
        ProfileSwitcherChip(model: profiles, onManage: onManageProfiles)
    }
}
