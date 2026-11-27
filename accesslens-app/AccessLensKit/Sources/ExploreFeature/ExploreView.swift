import APIClient
import DesignSystem
import Domain
import SwiftUI

/// Explore tab, Phase 01: list of places in the default area (map arrives in Phase 03).
public struct ExploreView: View {
    @Environment(\.placesService) private var placesService
    private let area: BoundingBox

    public init(area: BoundingBox) {
        self.area = area
    }

    public var body: some View {
        ExploreContent(model: ExploreViewModel(service: placesService, area: area))
            // Recreate the model when the injected service changes (e.g. previews).
            .id(ObjectIdentifier(placesService as AnyObject))
    }
}

struct ExploreContent: View {
    @State var model: ExploreViewModel

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("Explore", bundle: .module))
                .background(Color.al.canvas)
        }
        .task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView {
                Text("Loading places…", bundle: .module)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            EmptyStateView(
                title: String(localized: "No places with info here yet", bundle: .module),
                systemImage: "mappin.slash"
            )
        case .failed(let error):
            ErrorStateView(
                title: String(localized: "Couldn't load places", bundle: .module),
                message: Self.message(for: error),
                retry: { Task { await model.load() } }
            )
        case .loaded(let places, let truncated):
            List {
                Section {
                    ForEach(places) { PlaceRow(place: $0) }
                } footer: {
                    if truncated {
                        Text("Showing the first results only. Zoom in to see more.", bundle: .module)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .refreshable { await model.load() }
        }
    }

    static func message(for error: DomainError) -> String {
        switch error {
        case .offline: String(localized: "You're offline. Check your connection and try again.", bundle: .module)
        case .notConnected: String(localized: "The app isn't connected to the AccessLens service yet.", bundle: .module)
        case .unreachable: String(localized: "Can't reach the AccessLens service. Check the build's API address, then try again.", bundle: .module)
        case .rateLimited: String(localized: "Too many requests. Wait a moment and try again.", bundle: .module)
        default: String(localized: "Something went wrong on our side. Try again.", bundle: .module)
        }
    }
}

struct PlaceRow: View {
    let place: PlaceSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(place.name)
                .font(.headline)
                .foregroundStyle(Color.al.ink)
            Text(CategoryText.label(for: place.category))
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
            if let suitability = place.suitability {
                StatusBadge(status: suitability.status)
            }
            // Single column at accessibility text sizes (04 §7.2).
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
            layout { details }
        }
        .padding(.vertical, Spacing.xxs)
        .frame(minHeight: HitArea.minimum)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var details: some View {
        if place.isFixture {
            FixtureLabel()
        }
        let count = place.evidence?.publishedObservations ?? 0
        Text("\(count) observations", bundle: .module)
            .font(.footnote)
            .foregroundStyle(Color.al.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum CategoryText {
    static func label(for category: PlaceCategory) -> String {
        switch category {
        case .education: String(localized: "Education", bundle: .module)
        case .government: String(localized: "Government", bundle: .module)
        case .health: String(localized: "Health", bundle: .module)
        case .culture: String(localized: "Culture", bundle: .module)
        case .foodDrink: String(localized: "Food and drink", bundle: .module)
        case .retail: String(localized: "Shop", bundle: .module)
        case .transportHub: String(localized: "Transport", bundle: .module)
        case .park: String(localized: "Park", bundle: .module)
        case .sports: String(localized: "Sports", bundle: .module)
        case .religious: String(localized: "Place of worship", bundle: .module)
        case .office: String(localized: "Office", bundle: .module)
        case .accommodation: String(localized: "Accommodation", bundle: .module)
        case .other, .unknown: String(localized: "Other", bundle: .module)
        }
    }
}

#Preview("Loaded (fixtures)") {
    ExploreView(area: BoundingBox(minLon: -1, minLat: -1, maxLon: 1, maxLat: 1))
}

#Preview("Error") {
    ExploreView(area: BoundingBox(minLon: -1, minLat: -1, maxLon: 1, maxLat: 1))
        .environment(\.placesService, FakePlacesService(behavior: .fail(.offline)))
}

#Preview("Empty") {
    ExploreView(area: BoundingBox(minLon: -1, minLat: -1, maxLon: 1, maxLat: 1))
        .environment(\.placesService, FakePlacesService(behavior: .succeed(PlaceList(items: []))))
}
