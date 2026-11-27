import APIClient
import DesignSystem
import Domain
import MapKit
import SwiftUI

/// Explore tab (04 §5.3): map ⇄ list of places with personal statuses for the active profile, and search.
/// Navigation to the place page and the "For: Me" chip come from the app target (features never import each other).
public struct ExploreView: View {
    @Environment(\.placesService) private var placesService
    @Environment(\.suitabilityService) private var suitabilityService
    private let configuration: Configuration
    private let openPlace: Binding<UUID?>

    public struct Configuration {
        public var defaultCenter: Coordinate
        public var locationEnabled: Bool
        public var profileChip: AnyView?
        public var placeDestination: (UUID) -> AnyView

        public init(defaultCenter: Coordinate, locationEnabled: Bool, profileChip: AnyView?, placeDestination: @escaping (UUID) -> AnyView) {
            self.defaultCenter = defaultCenter
            self.locationEnabled = locationEnabled
            self.profileChip = profileChip
            self.placeDestination = placeDestination
        }
    }

    /// İAÜ Florya campus, T Blok — the default region when location is off or unknown (Phase 03 decision).
    public static let campus = Coordinate(lat: 40.989583, lon: 28.796667)

    /// - Parameters:
    ///   - defaultCenter: map centre before the user moves the map.
    ///   - locationEnabled: ask for When-In-Use location (the app passes false for fixture/UI-test runs).
    ///   - profileChip: toolbar chip for switching the active profile ("For: Me").
    ///   - placeDestination: the place detail screen for a place id.
    ///   - openPlace: set by the app target to show a place page from elsewhere (e.g. after publishing in the
    ///     capture flow, P05-T02); Explore pushes it on its own stack and resets the binding to `nil`.
    public init(
        defaultCenter: Coordinate = ExploreView.campus,
        locationEnabled: Bool = true,
        profileChip: AnyView? = nil,
        openPlace: Binding<UUID?> = .constant(nil),
        placeDestination: @escaping (UUID) -> AnyView
    ) {
        self.openPlace = openPlace
        configuration = Configuration(
            defaultCenter: defaultCenter, locationEnabled: locationEnabled,
            profileChip: profileChip, placeDestination: placeDestination
        )
    }

    public var body: some View {
        ExploreContent(
            model: ExploreViewModel(placesService: placesService, suitabilityService: suitabilityService),
            configuration: configuration,
            openPlace: openPlace
        )
        // Recreate the model when the injected services change (e.g. previews).
        .id(ObjectIdentifier(placesService as AnyObject))
    }
}

struct ExploreContent: View {
    enum Mode: Hashable { case map, list }

    /// Map span around the default centre (~1 km).
    static let defaultSpan = 0.01

    @State var model: ExploreViewModel
    let configuration: ExploreView.Configuration
    var openPlace: Binding<UUID?> = .constant(nil)
    @Environment(\.activeProfile) private var activeProfile
    @Environment(\.openURL) private var openURL
    @State private var location = LocationModel()
    @State private var mode: Mode = .map
    @State private var position: MapCameraPosition
    @State private var area: BoundingBox
    @State private var selection: UUID?
    @State private var path = NavigationPath()
    @State private var searchText = ""

    init(model: ExploreViewModel, configuration: ExploreView.Configuration, openPlace: Binding<UUID?> = .constant(nil)) {
        _model = State(initialValue: model)
        self.configuration = configuration
        self.openPlace = openPlace
        let center = CLLocationCoordinate2D(latitude: configuration.defaultCenter.lat, longitude: configuration.defaultCenter.lon)
        _position = State(initialValue: .region(MKCoordinateRegion(
            center: center, span: MKCoordinateSpan(latitudeDelta: Self.defaultSpan, longitudeDelta: Self.defaultSpan)
        )))
        _area = State(initialValue: BoundingBox(center: configuration.defaultCenter, latitudeDelta: Self.defaultSpan, longitudeDelta: Self.defaultSpan))
    }

    private struct LoadKey: Equatable {
        let area: BoundingBox
        let profile: NeedsProfileBody?
    }

    var body: some View {
        let profile = activeProfile.activeProfileBody
        NavigationStack(path: $path) {
            content
                .navigationTitle(Text("Explore", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .onChange(of: searchText) { _, text in if text.isEmpty { model.clearSearch() } }
                .safeAreaInset(edge: .top, spacing: 0) { banners }
                .safeAreaInset(edge: .bottom, spacing: 0) { chipBar }
                .background(Color.al.canvas)
                .navigationDestination(for: UUID.self) { configuration.placeDestination($0) }
        }
        .task(id: LoadKey(area: area, profile: profile)) {
            // Debounce viewport changes; a newer area or profile cancels this task.
            if model.hasLoaded { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            await model.load(area: area, profile: profile)
        }
        .task { if configuration.locationEnabled { location.start() } }
        // A place opened from another tab replaces whatever was on the stack: back returns to the map.
        .task(id: openPlace.wrappedValue) {
            guard let id = openPlace.wrappedValue else { return }
            selection = nil
            path = NavigationPath([id])
            openPlace.wrappedValue = nil
        }
        .sheet(item: Binding(get: { model.place(id: selection) }, set: { selection = $0?.id })) { place in
            PlacePreviewSheet(place: place, distanceMeters: distance(to: place)) {
                selection = nil
                path.append(place.id)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Picker(selection: $mode) {
                Text("Map", bundle: .module).tag(Mode.map)
                Text("List", bundle: .module).tag(Mode.list)
            } label: {
                Text("View", bundle: .module)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("explore.mode")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let results = model.searchResults, !searchText.isEmpty {
            searchList(results)
        } else if !model.hasLoaded {
            ProgressView { Text("Loading places…", bundle: .module) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch mode {
            case .map: map
            case .list: list
            }
        }
    }

    private var map: some View {
        Map(position: $position, selection: $selection) {
            if location.access == .allowed { UserAnnotation() }
            ForEach(model.places) { place in
                Annotation(place.name, coordinate: CLLocationCoordinate2D(latitude: place.location.lat, longitude: place.location.lon)) {
                    PlacePin(place: place, isSelected: selection == place.id)
                }
                .annotationTitles(.hidden)
                .tag(place.id)
            }
        }
        .mapControls {
            if location.access == .allowed { MapUserLocationButton() }
            MapCompass()
            MapScaleView()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            let region = context.region
            area = BoundingBox(
                center: Coordinate(lat: region.center.latitude, lon: region.center.longitude),
                latitudeDelta: region.span.latitudeDelta, longitudeDelta: region.span.longitudeDelta
            )
        }
        .accessibilityHint(Text("The same places are in the List view.", bundle: .module))
        .accessibilityIdentifier("explore.map")
    }

    private var list: some View {
        let places = ExploreViewModel.sorted(model.places, from: location.coordinate)
        return Group {
            if places.isEmpty {
                EmptyStateView(title: String(localized: "No places with info here yet", bundle: .module), systemImage: "mappin.slash")
            } else {
                List {
                    Section {
                        ForEach(places) { place in
                            NavigationLink(value: place.id) {
                                ExplorePlaceSummaryView(place: place, distanceMeters: distance(to: place))
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("explore.row-\(place.id.uuidString.lowercased())")
                        }
                    } footer: {
                        if model.truncated {
                            Text("Showing the first results only. Zoom in to see more.", bundle: .module)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .refreshable { await model.retry() }
            }
        }
    }

    private func searchList(_ results: [PlaceSummary]) -> some View {
        Group {
            if results.isEmpty {
                EmptyStateView(title: String(localized: "No places match “\(searchText)”", bundle: .module), systemImage: "magnifyingglass")
            } else {
                List {
                    Section {
                        ForEach(results) { place in
                            NavigationLink(value: place.id) {
                                ExplorePlaceSummaryView(place: model.place(id: place.id) ?? place, distanceMeters: distance(to: place))
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } header: {
                        Text("Search results", bundle: .module).foregroundStyle(Color.al.inkSecondary)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
    }

    /// "For: Me" chip in the bottom third (04 §8 one-handed use); not in the navigation bar, where text cannot grow
    /// with Dynamic Type.
    @ViewBuilder
    private var chipBar: some View {
        if let chip = configuration.profileChip {
            HStack { chip; Spacer(minLength: 0) }
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.xs)
        }
    }

    /// Banners above the map/list.
    @ViewBuilder
    private var banners: some View {
        VStack(spacing: Spacing.xs) {
            SearchField(text: $searchText) {
                Task { await model.search(searchText, near: location.coordinate ?? configuration.defaultCenter) }
            }
            if configuration.locationEnabled, location.access == .off {
                Banner(systemImage: "location.slash", text: Text("Location off — showing campus", bundle: .module)) {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Text("Settings", bundle: .module)
                    }
                    .accessibilityIdentifier("explore.locationSettings")
                }
            }
            if model.error != nil {
                Banner(systemImage: "exclamationmark.triangle.fill", text: Text(errorText)) {
                    Button {
                        Task { await model.retry() }
                    } label: {
                        Text("Retry", bundle: .module)
                    }
                    .accessibilityIdentifier("explore.retry")
                }
            }
            if model.searchError != nil, !searchText.isEmpty {
                Banner(systemImage: "exclamationmark.triangle.fill", text: Text("Search didn't work. Try again.", bundle: .module)) {
                    Button {
                        Task { await model.search(searchText, near: location.coordinate ?? configuration.defaultCenter) }
                    } label: {
                        Text("Retry", bundle: .module)
                    }
                }
            }
            if mode == .map, model.truncated, model.searchResults == nil {
                Banner(systemImage: "info.circle", text: Text("Showing the first results only. Zoom in to see more.", bundle: .module)) {
                    EmptyView()
                }
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        // Solid ground so banners never sit on map tiles or under the scroll-edge blur.
        .background(Color.al.canvas)
    }

    private var errorText: String {
        let reason = Self.message(for: model.error ?? .offline)
        return model.places.isEmpty ? reason : String(localized: "\(reason) Showing the last results.", bundle: .module)
    }

    private func distance(to place: PlaceSummary) -> Double? {
        location.coordinate.map { ExploreViewModel.distance(from: $0, to: place.location) }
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

/// Search field that scales with Dynamic Type (the system search bar's field is fixed-height and clips at large sizes).
struct SearchField: View {
    @Binding var text: String
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.al.inkSecondary)
                .accessibilityHidden(true)
            // Vertical axis so the field grows with Dynamic Type instead of clipping; Return submits.
            TextField(text: $text, prompt: Text("Search places", bundle: .module).foregroundStyle(Color.al.inkSecondary), axis: .vertical) {
                Text("Search places", bundle: .module)
            }
            .lineLimit(1...3)
            .submitLabel(.search)
            .onSubmit(onSubmit)
            .onChange(of: text) { _, value in
                guard value.contains("\n") else { return }
                text = value.replacingOccurrences(of: "\n", with: "")
                onSubmit()
            }
            .autocorrectionDisabled()
            .foregroundStyle(Color.al.ink)
            .accessibilityIdentifier("explore.search")
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Label {
                        Text("Clear search", bundle: .module)
                    } icon: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Color.al.inkSecondary)
                    .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xxs)
        .frame(minHeight: HitArea.minimum)
        .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Color.al.border.opacity(0.6), lineWidth: 1))
    }
}

/// Inline banner: glyph + text + one action; never colour alone.
struct Banner<Action: View>: View {
    let systemImage: String
    let text: Text
    @ViewBuilder let action: Action
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
        layout {
            Label {
                text.fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: systemImage)
            }
            .font(.subheadline)
            .foregroundStyle(Color.al.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            action
                .font(.subheadline.weight(.semibold))
                .tint(Color.al.brand)
                .frame(minHeight: HitArea.minimum)
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xxs)
        .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Color.al.border.opacity(0.6), lineWidth: 1))
    }
}

#Preview("Explore (fixtures)") {
    ExploreView(locationEnabled: false) { id in AnyView(Text(id.uuidString)) }
}
