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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var location = LocationModel()
    @State private var mode: Mode = .map
    @State private var position: MapCameraPosition
    @State private var area: BoundingBox
    @State private var selection: UUID?
    @State private var path = NavigationPath()
    @State private var searchText = ""
    /// Client-side filters over the loaded places (redesign: docs/ui-redesign/05 §1). Kept while the tab lives.
    @State private var filter = ExploreFilter()
    /// Map controls live in the bottom-right column (thumb reach), not under the status bar.
    @Namespace private var mapScope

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

    private var isSearching: Bool { model.searchResults != nil && !searchText.isEmpty }
    private var visiblePlaces: [PlaceSummary] { filter.apply(model.places) }
    private var selectedPlace: PlaceSummary? { model.place(id: selection) }

    var body: some View {
        let profile = activeProfile.activeProfileBody
        NavigationStack(path: $path) {
            content
                .safeAreaInset(edge: .top, spacing: 0) { header }
                .safeAreaInset(edge: .bottom, spacing: 0) { bottomArea }
                .mapScope(mapScope)
                .background(Color.al.canvas)
                // The floating header replaces the navigation bar; the title still names the back button.
                .navigationTitle(Text("Explore", bundle: .module))
                .toolbar(.hidden, for: .navigationBar)
                .onChange(of: searchText) { _, text in if text.isEmpty { model.clearSearch() } }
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

    // MARK: Map

    private var map: some View {
        Map(position: $position, selection: $selection, scope: mapScope) {
            if location.access == .allowed { UserAnnotation() }
            ForEach(visiblePlaces) { place in
                Annotation(place.name, coordinate: CLLocationCoordinate2D(latitude: place.location.lat, longitude: place.location.lon)) {
                    PlacePin(place: place, isSelected: selection == place.id)
                }
                .annotationTitles(.hidden)
                .tag(place.id)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapScaleView() }
        .onMapCameraChange(frequency: .onEnd) { context in
            let region = context.region
            area = BoundingBox(
                center: Coordinate(lat: region.center.latitude, lon: region.center.longitude),
                latitudeDelta: region.span.latitudeDelta, longitudeDelta: region.span.longitudeDelta
            )
        }
        // Full bleed: the floating header and bottom bar sit on the map.
        .ignoresSafeArea()
        .accessibilityHint(Text("The same places are in the List view.", bundle: .module))
        .accessibilityIdentifier("explore.map")
    }

    // MARK: List

    private var list: some View {
        let places = ExploreViewModel.sorted(visiblePlaces, from: location.coordinate)
        return Group {
            if places.isEmpty {
                if filter.isActive {
                    EmptyStateView(
                        title: String(localized: "No places match your filters", bundle: .module),
                        message: String(localized: "Clear the filters to see every place in this area.", bundle: .module),
                        systemImage: "line.3.horizontal.decrease.circle"
                    )
                } else {
                    EmptyStateView(
                        title: String(localized: "No places with info here yet", bundle: .module),
                        message: String(localized: "Move the map or search for a place by name.", bundle: .module),
                        systemImage: "mappin.slash"
                    )
                }
            } else {
                List {
                    // The count header is an ordinary row, not a pinned section header (those sit on a system
                    // material that the contrast audit samples).
                    listHeader(count: places.count)
                        .listRowBackground(Color.al.canvas)
                        .listRowSeparator(.hidden)
                    Section {
                        ForEach(places) { place in
                            NavigationLink(value: place.id) {
                                ExplorePlaceRow(place: place, distanceMeters: distance(to: place))
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("explore.row-\(place.id.uuidString.lowercased())")
                            .listRowBackground(Color.al.canvas)
                            .listRowSeparatorTint(Color.al.separator)
                            .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.page, bottom: Spacing.s, trailing: Spacing.m))
                        }
                    } footer: {
                        if model.truncated {
                            Text("Showing the first results only. Zoom in to see more.", bundle: .module)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .alHardScrollEdge([.top, .bottom])
                .refreshable { await model.retry() }
            }
        }
    }

    private func listHeader(count: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Places in this area", bundle: .module)
                .font(.alSectionTitle)
                .foregroundStyle(Color.al.ink)
                .accessibilityAddTraits(.isHeader)
            Text(location.coordinate == nil
                 ? String(localized: "\(count) places · sorted by name", bundle: .module)
                 : String(localized: "\(count) places · nearest first", bundle: .module))
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
        }
        .padding(.top, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowInsets(EdgeInsets(top: 0, leading: Spacing.page, bottom: 0, trailing: Spacing.m))
    }

    private func searchList(_ results: [PlaceSummary]) -> some View {
        Group {
            if results.isEmpty {
                EmptyStateView(
                    title: String(localized: "No places match “\(searchText)”", bundle: .module),
                    message: String(localized: "Check the spelling, or move the map and browse the places there.", bundle: .module),
                    systemImage: "magnifyingglass"
                )
            } else {
                List {
                    Text("Search results", bundle: .module)
                        .font(.alSectionTitle)
                        .foregroundStyle(Color.al.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Spacing.xs)
                        .listRowInsets(EdgeInsets(top: 0, leading: Spacing.page, bottom: 0, trailing: Spacing.m))
                        .listRowBackground(Color.al.canvas)
                        .listRowSeparator(.hidden)
                    Section {
                        ForEach(results) { place in
                            NavigationLink(value: place.id) {
                                ExplorePlaceRow(place: model.place(id: place.id) ?? place, distanceMeters: distance(to: place))
                            }
                            .accessibilityElement(children: .combine)
                            .listRowBackground(Color.al.canvas)
                            .listRowSeparatorTint(Color.al.separator)
                            .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.page, bottom: Spacing.s, trailing: Spacing.m))
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .alHardScrollEdge([.top, .bottom])
            }
        }
    }

    // MARK: Header (search, filters, notices)

    private var header: some View {
        VStack(spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                SearchField(text: $searchText) {
                    selection = nil
                    Task { await model.search(searchText, near: location.coordinate ?? configuration.defaultCenter) }
                }
                FilterMenu(filter: $filter, categories: ExploreFilter.categories(in: model.places))
            }
            if configuration.locationEnabled, location.access == .off {
                InlineNotice(Text("Location is off — showing the campus", bundle: .module), systemImage: "location.slash") {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Text("Settings", bundle: .module)
                    }
                    .accessibilityIdentifier("explore.locationSettings")
                }
            }
            if model.error != nil {
                InlineNotice(Text(errorText), systemImage: "exclamationmark.triangle.fill", tone: .caution) {
                    Button {
                        Task { await model.retry() }
                    } label: {
                        Text("Retry", bundle: .module)
                    }
                    .accessibilityIdentifier("explore.retry")
                }
            }
            if model.searchError != nil, !searchText.isEmpty {
                InlineNotice(Text("Search didn't work. Try again.", bundle: .module), systemImage: "exclamationmark.triangle.fill", tone: .caution) {
                    Button {
                        Task { await model.search(searchText, near: location.coordinate ?? configuration.defaultCenter) }
                    } label: {
                        Text("Retry", bundle: .module)
                    }
                }
            }
            if mode == .map, model.truncated, model.searchResults == nil {
                InlineNotice(Text("Showing the first results only. Zoom in to see more.", bundle: .module), systemImage: "info.circle")
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.xs)
        // On the map the controls float; over a list they sit on the canvas so rows never scroll under text.
        .background {
            if mode == .list || isSearching || !model.hasLoaded {
                Color.al.canvas.ignoresSafeArea(edges: .top)
            }
        }
    }

    // MARK: Bottom (thumb reach): selected place, profile, map/list

    private var bottomArea: some View {
        VStack(spacing: Spacing.s) {
            if mode == .map, !isSearching, let place = selectedPlace {
                PlaceCard(place: place, distanceMeters: distance(to: place), onOpen: {
                    path.append(place.id)
                }, onClose: { selection = nil })
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
            if mode == .map, !isSearching, selectedPlace == nil {
                HStack {
                    Spacer(minLength: 0)
                    VStack(spacing: Spacing.xs) {
                        MapCompass(scope: mapScope)
                        if location.access == .allowed {
                            MapUserLocationButton(scope: mapScope)
                                .buttonBorderShape(.circle)
                                .tint(Color.al.ink)
                        }
                    }
                }
            }
            // Side by side; stacked at accessibility text sizes so the chip's text never clips.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
            layout {
                if let chip = configuration.profileChip {
                    chip.layoutPriority(1)
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                modePicker
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: selection)
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.xs)
        .background {
            if mode == .list || isSearching {
                Color.al.canvas.ignoresSafeArea(edges: .bottom).overlay(alignment: .top) { Hairline() }
            }
        }
    }

    private var modePicker: some View {
        Picker(selection: $mode) {
            Label { Text("Map", bundle: .module) } icon: { Image(systemName: "map") }.tag(Mode.map)
            Label { Text("List", bundle: .module) } icon: { Image(systemName: "list.bullet") }.tag(Mode.list)
        } label: {
            Text("View", bundle: .module)
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .padding(Spacing.xxs)
        .alFloating(cornerRadius: Radius.control)
        .accessibilityIdentifier("explore.mode")
        .onChange(of: mode) { _, _ in selection = nil }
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

/// Category and tour filters applied to the places already loaded for the visible area (no extra requests).
struct ExploreFilter: Equatable {
    var categories: Set<PlaceCategory> = []
    var withTourOnly = false

    var isActive: Bool { !categories.isEmpty || withTourOnly }
    var count: Int { categories.count + (withTourOnly ? 1 : 0) }

    func apply(_ places: [PlaceSummary]) -> [PlaceSummary] {
        places.filter { place in
            (categories.isEmpty || categories.contains(place.category)) && (!withTourOnly || place.hasTour == true)
        }
    }

    /// Categories present in the loaded places, in a stable order.
    static func categories(in places: [PlaceSummary]) -> [PlaceCategory] {
        var seen: [PlaceCategory] = []
        for place in places where !seen.contains(place.category) { seen.append(place.category) }
        return seen.sorted { CategoryText.label(for: $0).localizedStandardCompare(CategoryText.label(for: $1)) == .orderedAscending }
    }
}

/// Filter button: a menu of the categories on the map plus "Has an indoor tour"; the applied count is shown as text.
struct FilterMenu: View {
    @Binding var filter: ExploreFilter
    let categories: [PlaceCategory]

    var body: some View {
        Menu {
            Toggle(isOn: $filter.withTourOnly) {
                Label { Text("Has an indoor tour", bundle: .module) } icon: { Image(systemName: "photo.on.rectangle.angled") }
            }
            if !categories.isEmpty {
                Section {
                    ForEach(categories, id: \.self) { category in
                        Toggle(isOn: Binding(
                            get: { filter.categories.contains(category) },
                            set: { on in if on { filter.categories.insert(category) } else { filter.categories.remove(category) } }
                        )) {
                            Label { Text(CategoryText.label(for: category)) } icon: { Image(systemName: CategorySymbol.name(for: category)) }
                        }
                    }
                } header: {
                    Text("Category", bundle: .module)
                }
            }
            if filter.isActive {
                Button(role: .destructive) { filter = ExploreFilter() } label: {
                    Label { Text("Clear filters", bundle: .module) } icon: { Image(systemName: "xmark.circle") }
                }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                    .font(.body.weight(.semibold))
                if filter.isActive {
                    Text(verbatim: "\(filter.count)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                }
            }
            .foregroundStyle(filter.isActive ? Color.al.onAccent : Color.al.ink)
            .padding(.horizontal, Spacing.s)
            .frame(minWidth: HitArea.minimum + 4, minHeight: HitArea.minimum + 4)
            .background(filter.isActive ? Color.al.accent : Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(filter.isActive ? Color.al.ink : Color.al.separator, lineWidth: 1))
            .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
        }
        .accessibilityLabel(Text("Filters", bundle: .module))
        .accessibilityValue(filter.isActive ? Text("\(filter.count) applied", bundle: .module) : Text("None applied", bundle: .module))
        .accessibilityIdentifier("explore.filter")
    }
}

/// Search field that scales with Dynamic Type (the system search bar's field is fixed-height and clips at large sizes).
struct SearchField: View {
    @Binding var text: String
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.al.ink)
                .accessibilityHidden(true)
            // Vertical axis so the field grows with Dynamic Type instead of clipping; Return submits.
            TextField(text: $text, prompt: Text("Where are you going?", bundle: .module).foregroundStyle(Color.al.inkSecondary), axis: .vertical) {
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
        .padding(.leading, Spacing.m)
        .padding(.trailing, Spacing.xxs)
        .padding(.vertical, Spacing.xxs)
        .frame(minHeight: HitArea.minimum + 4)
        .alFloating(cornerRadius: Radius.control)
    }
}

#Preview("Explore (fixtures)") {
    ExploreView(locationEnabled: false) { id in AnyView(Text(id.uuidString)) }
}
