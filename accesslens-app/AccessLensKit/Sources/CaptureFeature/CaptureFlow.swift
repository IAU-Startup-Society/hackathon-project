import APIClient
import DesignSystem
import Domain
import MapKit
import SwiftUI
import UIKit

/// Save to place (04 §5.7, P02-T15/T19). Presented by the app target from Lens with the scan to save.
public struct CaptureFlowView: View {
    @Environment(\.captureService) private var capture
    @Environment(\.lensService) private var lens
    @Environment(\.connectionsService) private var connections
    @State private var model: CaptureFlowModel?
    private let draft: CaptureDraft
    private let makeLocation: @MainActor () -> any LocationProviding
    private let onClose: () -> Void
    private let onViewPlace: ((UUID) -> Void)?

    /// - Parameter onViewPlace: opens the place page after a publish ("View place", P05-T02); the app target
    ///   closes the flow and shows the place in Explore. `nil` hides the button.
    public init(
        draft: CaptureDraft,
        location: @escaping @MainActor () -> any LocationProviding = { CoreLocationProvider() },
        onClose: @escaping () -> Void,
        onViewPlace: ((UUID) -> Void)? = nil
    ) {
        self.draft = draft
        makeLocation = location
        self.onClose = onClose
        self.onViewPlace = onViewPlace
    }

    public var body: some View {
        if let model {
            CaptureFlowContent(model: model, onClose: onClose, onViewPlace: onViewPlace)
        } else {
            ProgressView().onAppear {
                model = CaptureFlowModel(draft: draft, capture: capture, lens: lens, location: makeLocation(), connections: connections)
            }
        }
    }
}

struct CaptureFlowContent: View {
    @Bindable var model: CaptureFlowModel
    let onClose: () -> Void
    var onViewPlace: ((UUID) -> Void)?
    @State private var invitePresented = false

    var body: some View {
        NavigationStack(path: $model.path) {
            PlaceStepView(model: model, invite: { invitePresented = true })
                .navigationDestination(for: CaptureFlowModel.Step.self) { step in
                    switch step {
                    case .addPlace: AddPlaceView(model: model, invite: { invitePresented = true })
                    case .checkpoint: CheckpointStepView(model: model, invite: { invitePresented = true })
                    case .stepFree: StepFreeView(model: model)
                    case .connect: ConnectStepView(model: model)
                    case .publish: PublishView(model: model, invite: { invitePresented = true })
                    case .done: DoneView(model: model, invite: { invitePresented = true }, close: onClose, viewPlace: onViewPlace)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(C("Close"), action: onClose) }
                }
        }
        .tint(Color.al.brand)
        .task { await model.start() }
        .sheet(isPresented: $invitePresented) { InviteSheet(model: model) }
    }
}

// MARK: - 1. Place

struct PlaceStepView: View {
    let model: CaptureFlowModel
    let invite: () -> Void

    var body: some View {
        List {
            Section(C("Your location")) {
                switch model.location {
                case .idle, .locating:
                    HStack { ProgressView(); Text(C("Finding your location…")) }
                case .located(let fix):
                    Label(CaptureText.accuracy(fix.accuracyM), systemImage: "location")
                case .denied:
                    Text(C("Location is off. Pick the spot on the map instead."))
                    MapSpotPicker(model: model)
                case .unavailable:
                    Text(C("Couldn't get a location fix here. Try again, or pick the spot on the map."))
                    Button(C("Try again")) { Task { await model.locate() } }
                    MapSpotPicker(model: model)
                }
            }
            if model.loadingPlaces {
                Section { HStack { ProgressView(); Text(C("Looking for AccessLens places nearby…")) } }
            }
            if let error = model.placesError {
                Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color) }
            }
            if model.fix != nil {
                Section {
                    if model.nearby.isEmpty, !model.loadingPlaces {
                        Text(C("No AccessLens places within 150 m yet."))
                            .foregroundStyle(Color.al.inkSecondary)
                    }
                    ForEach(model.nearby) { PlaceRow(model: model, place: $0) }
                } header: {
                    Text(C("Nearby AccessLens places"))
                }
                if !model.further.isEmpty {
                    Section(C("Further away")) {
                        ForEach(model.further) { PlaceRow(model: model, place: $0) }
                    }
                }
            }
            Section {
                Button {
                    model.beginAddPlace()
                } label: {
                    Label(C("Add this place"), systemImage: "plus.circle")
                }
                .disabled(model.fix == nil)
                .accessibilityIdentifier("capture.addPlace")
            } footer: {
                Text(C("The first person who scans a place adds it. Name it the way people on site would."))
            }
            if model.needsInvite || (model.user != nil && !model.isContributor) {
                Section { InviteHint(invite: invite) }
            }
        }
        .navigationTitle(C("Save to place"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
    }
}

struct PlaceRow: View {
    let model: CaptureFlowModel
    let place: PlaceSummary

    var body: some View {
        Button {
            Task { await model.choosePlace(id: place.id) }
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(place.name).font(.body.weight(.semibold))
                HStack(spacing: Spacing.xs) {
                    Text(CaptureText.category(place.category))
                    if let d = model.distance(to: place) { Text("· " + CaptureText.distance(d)) }
                }
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
                if place.isFixture { FixtureLabel() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(C("Saves your findings to this place."))
    }
}

/// Pick a spot by moving the map under a centre pin (location permission off).
struct MapSpotPicker: View {
    let model: CaptureFlowModel
    @State private var position: MapCameraPosition = .automatic
    @State private var center: CLLocationCoordinate2D?

    var body: some View {
        VStack(spacing: Spacing.s) {
            Map(position: $position)
                .frame(height: 220)
                .overlay { CentrePin() }
                .onMapCameraChange(frequency: .onEnd) { context in center = context.region.center }
                .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                .accessibilityLabel(C("Map. Move it so the pin is on the place."))
            Button(C("Use this spot")) {
                guard let center else { return }
                Task { await model.useMapSpot(Coordinate(lat: center.latitude, lon: center.longitude)) }
            }
            .buttonStyle(.alPrimary)
            .disabled(center == nil)
        }
        .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.s, bottom: Spacing.s, trailing: Spacing.s))
    }
}

struct CentrePin: View {
    var body: some View {
        Image(systemName: "mappin")
            .font(.system(size: 34, weight: .bold))
            .foregroundStyle(ColorToken.statusBarrier.color)
            .shadow(radius: 2)
            .offset(y: -17)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct InviteHint: View {
    let invite: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(C("Guests can save findings privately. Contributors can add places and publish."))
                .font(.subheadline)
            Button(C("Have an invite code?"), action: invite)
                .accessibilityIdentifier("capture.inviteCode")
        }
    }
}

// MARK: - Add this place (ADR-021)

struct AddPlaceView: View {
    @Bindable var model: CaptureFlowModel
    let invite: () -> Void
    @State private var position: MapCameraPosition = .automatic
    @State private var applePresented = false

    var body: some View {
        Form {
            Section {
                TextField(C("Name, e.g. T Blok"), text: $model.newPlaceName)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("capture.placeName")
                Picker(C("Category"), selection: $model.newPlaceCategory) {
                    ForEach(CaptureText.categories, id: \.self) { Text(CaptureText.category($0)).tag($0) }
                }
            } footer: {
                Text(C("Type the name yourself. AccessLens doesn't copy names or addresses from Apple Maps."))
            }
            Section {
                if let pin = model.pin {
                    Map(position: $position) {
                        if let accuracy = model.pinAccuracyM, model.pinSource == .gpsCapture, let fix = model.fix {
                            MapCircle(center: CLLocationCoordinate2D(latitude: fix.coordinate.lat, longitude: fix.coordinate.lon), radius: accuracy)
                                .foregroundStyle(.blue.opacity(0.15))
                                .stroke(.blue.opacity(0.6), lineWidth: 1)
                        }
                    }
                    .frame(height: 260)
                    .overlay { CentrePin() }
                    .onMapCameraChange(frequency: .onEnd) { context in
                        model.movePin(to: Coordinate(lat: context.region.center.latitude, lon: context.region.center.longitude))
                    }
                    .onAppear {
                        position = .region(MKCoordinateRegion(
                            center: CLLocationCoordinate2D(latitude: pin.lat, longitude: pin.lon),
                            latitudinalMeters: 250, longitudinalMeters: 250
                        ))
                    }
                    .listRowInsets(EdgeInsets())
                    .accessibilityElement()
                    .accessibilityLabel(C("Map with the place pin"))
                    .accessibilityValue(model.pinSource == .gpsCapture ? CaptureText.accuracy(model.pinAccuracyM) : C("Set on the map"))
                    .accessibilityActions {
                        Button(C("Move pin 5 m north")) { model.nudgePin(northMeters: 5, eastMeters: 0); recenter() }
                        Button(C("Move pin 5 m south")) { model.nudgePin(northMeters: -5, eastMeters: 0); recenter() }
                        Button(C("Move pin 5 m east")) { model.nudgePin(northMeters: 0, eastMeters: 5); recenter() }
                        Button(C("Move pin 5 m west")) { model.nudgePin(northMeters: 0, eastMeters: -5); recenter() }
                    }
                    Label(
                        model.pinSource == .gpsCapture ? CaptureText.accuracy(model.pinAccuracyM) : C("Pin set on the map"),
                        systemImage: model.pinSource == .gpsCapture ? "location" : "hand.draw"
                    )
                    .font(.subheadline)
                    if model.fix?.accuracyM != nil, model.pinSource == .mapPin {
                        Button(C("Back to my location")) { model.resetPinToFix(); recenter() }
                    }
                }
            } header: {
                Text(C("Pin"))
            } footer: {
                Text(C("Indoors, the phone's location can be off. Move the map so the pin sits on the entrance."))
            }
            Section {
                Button {
                    applePresented = true
                } label: {
                    if let name = model.applePlaceDisplayName {
                        Label(C("Linked to Apple Maps: \(name)"), systemImage: "link")
                    } else {
                        Label(C("Link an Apple Maps place (optional)"), systemImage: "link")
                    }
                }
                if model.applePlaceID != nil {
                    Button(C("Remove link"), role: .destructive) { model.linkApplePlace(id: nil, displayName: nil) }
                }
            } footer: {
                Text(C("Only Apple's place ID is stored, as a link."))
            }
            if let error = model.formError {
                Section {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color)
                    if model.needsInvite { Button(C("Have an invite code?"), action: invite) }
                }
            }
            Section {
                Button {
                    Task { await model.createPlace() }
                } label: {
                    HStack {
                        if model.creatingPlace { ProgressView() }
                        Text(C("Add place"))
                    }
                    .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .buttonStyle(.alPrimary)
                .disabled(!model.canCreatePlace)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("capture.createPlace")
            }
        }
        .navigationTitle(C("Add this place"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .sheet(item: Binding(
            get: { model.duplicates.map { DuplicateList(candidates: $0) } },
            set: { if $0 == nil { model.duplicates = nil } }
        )) { list in
            DuplicateSheet(model: model, candidates: list.candidates)
        }
        .sheet(isPresented: $applePresented) { ApplePlaceSearch(model: model) }
    }

    private func recenter() {
        guard let pin = model.pin else { return }
        position = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: pin.lat, longitude: pin.lon), latitudinalMeters: 250, longitudinalMeters: 250
        ))
    }
}

struct DuplicateList: Identifiable {
    let candidates: [DuplicateCandidate]
    var id: String { candidates.map(\.id.uuidString).joined() }
}

/// `409 possible_duplicate`: "Is it one of these?" / "No, create new" (→ `confirmNotDuplicate`).
struct DuplicateSheet: View {
    let model: CaptureFlowModel
    let candidates: [DuplicateCandidate]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(candidates) { candidate in
                        Button {
                            dismiss()
                            Task { await model.choosePlace(id: candidate.id) }
                        } label: {
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(candidate.name).font(.body.weight(.semibold))
                                Text(CaptureText.category(candidate.category) + " · " + CaptureText.distance(candidate.distanceM))
                                    .font(.subheadline)
                                    .foregroundStyle(Color.al.inkSecondary)
                            }
                        }
                    }
                } header: {
                    Text(C("There are places very close to your pin."))
                }
                Section {
                    Button(C("No, create new")) {
                        dismiss()
                        Task { await model.createPlace(confirmNotDuplicate: true) }
                    }
                    .accessibilityIdentifier("capture.createAnyway")
                }
            }
            .navigationTitle(C("Is it one of these?"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color.al.canvas)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(C("Cancel")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Optional Apple Maps link. Names are shown to help choose but never stored or sent; only the Place ID is kept.
struct ApplePlaceSearch: View {
    let model: CaptureFlowModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var searching = false

    var body: some View {
        NavigationStack {
            List {
                if searching { HStack { ProgressView(); Text(C("Searching Apple Maps…")) } }
                ForEach(results, id: \.self) { item in
                    Button {
                        model.linkApplePlace(id: item.identifier?.rawValue, displayName: item.name)
                        dismiss()
                    } label: {
                        Text(item.name ?? C("Unnamed place"))
                    }
                    .disabled(item.identifier == nil)
                }
                if !searching, results.isEmpty, !query.isEmpty {
                    Text(C("No Apple Maps places found here.")).foregroundStyle(Color.al.inkSecondary)
                }
            }
            .searchable(text: $query, prompt: C("Search near the pin"))
            .onSubmit(of: .search) { Task { await search() } }
            .task { await search() }
            .navigationTitle(C("Link Apple Maps place"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color.al.canvas)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(C("Cancel")) { dismiss() } } }
        }
    }

    private func search() async {
        guard let pin = model.pin else { return }
        let center = CLLocationCoordinate2D(latitude: pin.lat, longitude: pin.lon)
        searching = true
        defer { searching = false }
        if query.isEmpty {
            let request = MKLocalPointsOfInterestRequest(center: center, radius: 200)
            results = (try? await MKLocalSearch(request: request).start().mapItems) ?? []
        } else {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.region = MKCoordinateRegion(center: center, latitudinalMeters: 600, longitudinalMeters: 600)
            results = (try? await MKLocalSearch(request: request).start().mapItems) ?? []
        }
    }
}

// MARK: - 2. Checkpoint

struct CheckpointStepView: View {
    let model: CaptureFlowModel
    let invite: () -> Void
    @State private var newPresented = false

    var body: some View {
        List {
            if let place = model.place {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(place.name).font(.headline)
                        if place.isFixture { FixtureLabel() }
                    }
                }
                let byFloor = Dictionary(grouping: place.checkpoints, by: \.floorId)
                let floors = place.floors.sorted { $0.levelIndex < $1.levelIndex }
                ForEach(floors) { floor in
                    if let items = byFloor[floor.id], !items.isEmpty {
                        Section(floor.label) { ForEach(items) { CheckpointRow(model: model, checkpoint: $0) } }
                    }
                }
                if let unassigned = byFloor[nil], !unassigned.isEmpty {
                    Section(C("Other checkpoints")) { ForEach(unassigned) { CheckpointRow(model: model, checkpoint: $0) } }
                }
                if place.checkpoints.isEmpty {
                    Section { Text(C("No checkpoints here yet.")).foregroundStyle(Color.al.inkSecondary) }
                }
            }
            Section {
                Button {
                    newPresented = true
                } label: {
                    Label(C("Add a checkpoint"), systemImage: "plus.circle")
                }
                .disabled(model.checkpointCreationUnavailable)
                .accessibilityIdentifier("capture.addCheckpoint")
                if model.checkpointCreationUnavailable {
                    Text(C("Can't create checkpoints yet. Choose an existing one."))
                        .foregroundStyle(Color.al.inkSecondary)
                }
                if model.needsInvite { Button(C("Have an invite code?"), action: invite) }
            } footer: {
                Text(C("A checkpoint is a spot inside the place, like \"Main entrance\" or \"Lift, 1st floor\". Phones can't tell floors, so pick it yourself."))
            }
        }
        .navigationTitle(C("Where exactly?"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .sheet(isPresented: $newPresented) { NewCheckpointSheet(model: model) }
    }
}

struct CheckpointRow: View {
    let model: CaptureFlowModel
    let checkpoint: Checkpoint

    var body: some View {
        Button {
            model.chooseCheckpoint(checkpoint)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(checkpoint.name).font(.body.weight(.semibold))
                    Text(CaptureText.checkpointType(checkpoint.type) + (checkpoint.isPrimaryEntrance ? " · " + C("Main entrance") : ""))
                        .font(.subheadline)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                Spacer()
                if model.checkpoint?.id == checkpoint.id { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(model.checkpoint?.id == checkpoint.id ? .isSelected : [])
    }
}

struct NewCheckpointSheet: View {
    let model: CaptureFlowModel
    @Environment(\.dismiss) private var dismiss
    @State private var type: CheckpointType = .entrance
    @State private var name = ""
    @State private var level = 0
    @State private var floorLabel = ""
    @State private var onMainRoute = true
    @State private var primaryEntrance = false

    var body: some View {
        NavigationStack {
            Form {
                Picker(C("Type"), selection: $type) {
                    ForEach(CaptureText.checkpointTypes, id: \.self) { Text(CaptureText.checkpointType($0)).tag($0) }
                }
                TextField(C("Name, e.g. Side entrance (east)"), text: $name)
                    .accessibilityIdentifier("capture.checkpointName")
                Section {
                    Stepper(value: $level, in: -10...200) {
                        Text(level == 0 ? C("Floor: entrance level (0)") : C("Floor: \(level)"))
                    }
                    TextField(C("Floor name (optional), e.g. Ground floor"), text: $floorLabel)
                } footer: {
                    Text(C("0 is the level of the main entrance."))
                }
                Toggle(C("On the main route"), isOn: $onMainRoute)
                if type == .entrance {
                    Toggle(C("This is the main entrance"), isOn: $primaryEntrance)
                }
                if let error = model.formError {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color)
                }
            }
            .navigationTitle(C("Add a checkpoint"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color.al.canvas)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(C("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(C("Add")) {
                        Task {
                            let ok = await model.createCheckpoint(NewCheckpoint(
                                type: type, name: name, floorLevelIndex: level,
                                floorLabel: floorLabel.trimmingCharacters(in: .whitespaces).isEmpty ? nil : floorLabel,
                                isPrimaryEntrance: type == .entrance && primaryEntrance, onMainRoute: onMainRoute
                            ))
                            if ok || model.checkpointCreationUnavailable { dismiss() }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || model.creatingCheckpoint)
                }
            }
        }
    }
}

// MARK: - 3. Entrance question

struct StepFreeView: View {
    let model: CaptureFlowModel

    var body: some View {
        List {
            Section {
                Text(C("Is there a way in without steps at this entrance?"))
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(C("Answer from what you see on site. AI suggestions never answer this."))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
            }
            Section(C("Yes")) {
                ForEach(StepFreeVia.allCases, id: \.self) { via in
                    Button(C("Yes — \(CaptureText.via(via).lowercased())")) { Task { await model.answerStepFree(.yes(via)) } }
                }
            }
            Section {
                Button(C("No")) { Task { await model.answerStepFree(.no) } }
                Button(C("Not sure")) { Task { await model.answerStepFree(.notSure) } }
                    .accessibilityHint(C("Nothing is saved for this question."))
            }
            if let error = model.formError {
                Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color) }
            }
        }
        .navigationTitle(model.checkpoint?.name ?? C("Entrance"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
    }
}

// MARK: - 4–6. Review, publish preview, attestations

struct PublishView: View {
    @Bindable var model: CaptureFlowModel
    let invite: () -> Void

    var body: some View {
        Form {
            Section {
                Text(destination).font(.headline)
            }
            Section(C("Will be published")) {
                if model.publishable.isEmpty {
                    Text(C("Nothing confirmed yet. Confirm findings in Lens first.")).foregroundStyle(Color.al.inkSecondary)
                }
                ForEach(model.publishable) { finding in
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(CaptureText.feature(finding.featureType)).font(.body.weight(.semibold))
                        if finding.isFixture { DemoResultLabel() }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !model.unreviewed.isEmpty {
                Section(C("Not confirmed — stays private")) {
                    ForEach(model.unreviewed) { Text(CaptureText.feature($0.featureType)).foregroundStyle(Color.al.inkSecondary) }
                }
            }
            if !model.evidenceFrames.isEmpty {
                Section {
                    ForEach(model.evidenceFrames) { frame in
                        Toggle(isOn: Binding(
                            get: { model.includedMediaIds.contains(frame.mediaId) },
                            set: { on in if on { model.includedMediaIds.insert(frame.mediaId) } else { model.includedMediaIds.remove(frame.mediaId) } }
                        )) {
                            HStack(spacing: Spacing.s) {
                                if let data = model.draft.evidenceImages[frame.clientFrameId], let image = UIImage(data: data) {
                                    Image(uiImage: image).resizable().scaledToFill().frame(width: 56, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .accessibilityHidden(true)
                                }
                                Text(C("Publish this photo"))
                            }
                        }
                    }
                } header: {
                    Text(C("Photos that become public"))
                } footer: {
                    Text(C("Photos are re-encoded without location or camera data. Faces are not blurred automatically yet — leave a photo out if anyone can be recognised."))
                }
            }
            if model.hasFixtureFindings {
                Section {
                    Label(C("Recorded demo results can't be published to a real place. They stay private."), systemImage: "play.rectangle")
                }
            }
            Section(C("Before you publish")) {
                Toggle(C("I had permission to take these photos"), isOn: $model.attestation.hadPermissionToCapture)
                Toggle(C("No identifiable people are visible"), isOn: $model.attestation.noIdentifiablePeople)
                Toggle(C("This is not a private or sensitive space"), isOn: $model.attestation.notASensitiveSpace)
            }
            if let error = model.publishError {
                Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color) }
            }
            Section {
                if model.isContributor {
                    Button {
                        Task { await model.publish() }
                    } label: {
                        HStack {
                            if model.publishing { ProgressView() }
                            Text(C("Publish"))
                        }
                        .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                    }
                    .buttonStyle(.alPrimary)
                    .disabled(!model.canPublish)
                    .accessibilityIdentifier("capture.publish")
                } else {
                    Button {
                        model.savePrivately()
                    } label: {
                        Text(C("Save privately")).frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                    }
                    .buttonStyle(.alPrimary)
                    .accessibilityIdentifier("capture.savePrivately")
                    InviteHint(invite: invite)
                }
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle(C("Review and publish"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .task { await model.loadScan() }
    }

    private var destination: String {
        let place = model.place?.name ?? ""
        guard let checkpoint = model.checkpoint else { return place }
        return place + " — " + checkpoint.name
    }
}

struct DemoResultLabel: View {
    var body: some View {
        // Neutral like the "Demo fixture" label: a recorded result is labelled, not highlighted (redesign 03 §5).
        Label(C("Recorded demo result"), systemImage: "play.rectangle")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, Spacing.xxs)
            .background(Color.al.subtle, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.al.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
            .foregroundStyle(Color.al.ink)
    }
}

// MARK: - 7. Done

struct DoneView: View {
    let model: CaptureFlowModel
    let invite: () -> Void
    let close: () -> Void
    var viewPlace: ((UUID) -> Void)?

    var body: some View {
        List {
            switch model.outcome {
            case .published(let result):
                Section {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Image(systemName: result.published.isEmpty ? "tray" : "checkmark.seal.fill")
                            .font(.title.weight(.semibold))
                            .foregroundStyle(Color.al.onAccent)
                            .frame(width: 64, height: 64)
                            .background(result.published.isEmpty ? Color.al.subtle : Color.al.accent, in: Circle())
                            .accessibilityHidden(true)
                        Text(result.published.isEmpty ? C("Nothing was published") : C("Published to \(destination)"))
                            .font(.title3.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        if !result.published.isEmpty {
                            Text(C("Findings now public: \(result.published.count) · Photos now public: \(result.publishedMediaIds.count)"))
                        }
                    }
                }
                if !result.skipped.isEmpty {
                    Section(C("Not published")) {
                        ForEach(result.skipped, id: \.id) { skip in
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(model.finding(skip.id).map { CaptureText.feature($0.featureType) } ?? C("Finding"))
                                    .font(.body.weight(.semibold))
                                Text(CaptureText.skipReason(skip.code)).font(.subheadline)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            case .savedPrivately:
                Section {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Image(systemName: "lock.fill")
                            .font(.title.weight(.semibold))
                            .foregroundStyle(Color.al.ink)
                            .frame(width: 64, height: 64)
                            .background(Color.al.subtle, in: Circle())
                            .accessibilityHidden(true)
                        Text(C("Saved privately")).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text(C("Your findings are kept privately for 7 days. Only contributors can publish to a place."))
                    }
                }
                Section { InviteHint(invite: invite) }
            case nil:
                EmptyView()
            }
            Section {
                if let placeID = model.publishedPlaceID, let viewPlace {
                    Button { viewPlace(placeID) } label: {
                        Label(C("View place"), systemImage: "map")
                    }
                    .buttonStyle(.alPrimary)
                    .accessibilityHint(C("Opens the place page in Explore."))
                    .accessibilityIdentifier("capture.viewPlace")
                }
                Button(C("Done"), action: close)
                    .buttonStyle(model.publishedPlaceID != nil && viewPlace != nil ? ALButtonStyle(.secondary) : ALButtonStyle(.primary))
                    .accessibilityIdentifier("capture.done")
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .navigationTitle(C("Done"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .navigationBarBackButtonHidden()
    }

    private var destination: String {
        let place = model.place?.name ?? ""
        guard let checkpoint = model.checkpoint else { return place }
        return place + " — " + checkpoint.name
    }
}

// MARK: - Invite

struct InviteSheet: View {
    let model: CaptureFlowModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var handle = ""
    @State private var error: String?
    @State private var working = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(C("Invite code"), text: $code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("invite.code")
                    TextField(C("Public name, e.g. ayse-k"), text: $handle)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("invite.handle")
                } footer: {
                    Text(C("Your public name is shown with what you publish. Use 3–32 lowercase letters, digits or dashes."))
                }
                if let error { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color) }
                if model.isContributor { Label(C("You're a contributor now."), systemImage: "checkmark.circle") }
            }
            .navigationTitle(C("Have an invite code?"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color.al.canvas)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(C("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(C("Redeem")) {
                        working = true
                        Task {
                            error = await model.redeemInvite(code: code, handle: handle)
                            working = false
                            if error == nil { dismiss() }
                        }
                    }
                    .disabled(code.count < 4 || handle.count < 3 || working)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
