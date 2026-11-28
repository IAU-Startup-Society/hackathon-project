import APIClient
import DesignSystem
import Domain
import ExploreFeature
import PlaceFeature
import ProfileFeature
import RouteFeature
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
    /// A tour stop opened from AccessPath ("View photo"), shown full screen over the Explore stack.
    @State private var tourStop: RouteTourStopItem?

    var body: some View {
        ExploreView(
            // Fixture runs (UI tests, builds without an API URL) do not ask for location.
            locationEnabled: dataSource == .live,
            profileChip: AnyView(chip),
            openPlace: openPlace,
            placeDestination: { id in
                AnyView(PlaceDetailView(placeID: id, profileChip: AnyView(chip)) {
                    TourEntryView(placeID: id)
                    RouteEntryView(placeID: id, openTourStop: { tourID, nodeID in
                        tourStop = RouteTourStopItem(tourID: tourID, nodeID: nodeID)
                    })
                })
            }
        )
        .fullScreenCover(item: $tourStop) { stop in
            TourViewerView(tourID: stop.tourID, initialNodeID: stop.nodeID)
        }
    }

    private var chip: some View {
        ProfileSwitcherChip(model: profiles, onManage: onManageProfiles)
    }
}

/// A tour stop to present from a route step ("View photo").
private struct RouteTourStopItem: Identifiable {
    let tourID: UUID
    let nodeID: UUID
    var id: UUID { nodeID }
}
