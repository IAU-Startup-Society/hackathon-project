import Domain
import Foundation
import Observation

/// Save to place (P02-T15 + T19, 04 §5.7, ADR-021): place (nearby or new) → checkpoint (existing or new) →
/// entrance question → review → publish preview with attestations → Publish (contributor) / Saved privately (guest).
@MainActor
@Observable
public final class CaptureFlowModel {
    public enum Step: Hashable, Sendable {
        case addPlace
        case checkpoint
        case stepFree
        /// "From here you can reach…" (P04-T11, optional, contributors only).
        case connect
        case publish
        case done
    }

    public enum LocationState: Equatable, Sendable {
        case idle
        case locating
        case located(LocationFix)
        /// Permission off: the contributor picks the spot on the map.
        case denied
        case unavailable
    }

    /// "Is there a way in without steps at this entrance?"
    public enum StepFreeAnswer: Equatable, Sendable {
        case yes(StepFreeVia)
        case no
        case notSure
    }

    public enum Outcome: Equatable, Sendable {
        case published(PublishResult)
        case savedPrivately
    }

    /// Nearby radius (ADR-021) and the wider "further away" ring that brings in a known place such as the seeded
    /// T Blok when the fix is imprecise.
    public static let nearbyRadiusM = 150.0
    public static let furtherRadiusM = 2000.0

    public let draft: CaptureDraft
    public var path: [Step] = []

    public private(set) var user: CurrentUser?
    public private(set) var location: LocationState = .idle
    public private(set) var nearby: [PlaceSummary] = []
    public private(set) var further: [PlaceSummary] = []
    public private(set) var loadingPlaces = false
    public private(set) var placesError: String?

    public private(set) var place: PlaceDetail?
    public private(set) var checkpoint: Checkpoint?

    // "Add this place" form
    public var newPlaceName = ""
    public var newPlaceCategory: PlaceCategory = .education
    public private(set) var pin: Coordinate?
    public private(set) var pinSource: PinSource = .gpsCapture
    public private(set) var pinAccuracyM: Double?
    /// Apple Maps Place ID — the only MapKit value sent or stored (ADR-011).
    public private(set) var applePlaceID: String?
    /// Shown in this session only ("Linked: …"); never sent, never stored.
    public private(set) var applePlaceDisplayName: String?
    public var duplicates: [DuplicateCandidate]?
    public private(set) var creatingPlace = false
    public var formError: String?
    /// The server said contributors only: show "Have an invite code?".
    public private(set) var needsInvite = false

    // Checkpoint
    public private(set) var checkpointCreationUnavailable = false
    public private(set) var creatingCheckpoint = false

    // Review and publish
    public private(set) var scan: ScanDetail?
    public private(set) var scanError: String?
    public var attestation = PublishAttestation()
    public var includedMediaIds: Set<UUID> = []
    public private(set) var publishing = false
    public var publishError: String?
    public private(set) var outcome: Outcome?
    public private(set) var stepFreeSaved: StepFreeAnswer?

    @ObservationIgnored private let capture: any CaptureService
    @ObservationIgnored private let lens: any LensService
    @ObservationIgnored private let locationProvider: any LocationProviding
    @ObservationIgnored let connectionsService: (any ConnectionsService)?

    // Connections (P04-T11)
    public internal(set) var existingConnections: [CheckpointConnection] = []
    public internal(set) var addedConnections: [CheckpointConnection] = []
    public internal(set) var savingConnection = false
    public var connectError: String?

    public init(
        draft: CaptureDraft, capture: any CaptureService, lens: any LensService, location: any LocationProviding,
        connections: (any ConnectionsService)? = nil
    ) {
        self.draft = draft
        self.capture = capture
        self.lens = lens
        self.locationProvider = location
        self.connectionsService = connections
        if let fix = draft.location { self.location = .located(fix) }
    }

    // MARK: Derived

    public var isContributor: Bool {
        guard let role = user?.role else { return false }
        return [.contributor, .verifier, .moderator, .admin].contains(role)
    }

    public var fix: LocationFix? {
        if case .located(let fix) = location { return fix }
        return nil
    }

    /// Confirmed, unpublished findings: what Publish sends.
    public var publishable: [Finding] {
        (scan?.findings ?? []).filter { $0.reviewState.isConfirmed && $0.publicationState != .published }
    }

    /// AI suggestions nobody confirmed: listed, never published.
    public var unreviewed: [Finding] {
        (scan?.findings ?? []).filter { $0.reviewState == .suggested }
    }

    public var hasFixtureFindings: Bool { publishable.contains { $0.isFixture } }

    /// The place to open from the Done screen ("View place", P05-T02): set only once something was actually
    /// published there — saved-privately or all-skipped results are not on the place page.
    public var publishedPlaceID: UUID? {
        guard case .published(let result) = outcome, !result.published.isEmpty else { return nil }
        return place?.id
    }

    /// Evidence keyframes behind the publishable findings (candidates to become public photos).
    public var evidenceFrames: [ScanFrame] {
        let ids = Set(publishable.compactMap(\.evidenceFrameId))
        return (scan?.frames ?? []).filter { ids.contains($0.id) }
    }

    public var isEntranceCheckpoint: Bool { checkpoint?.type == .entrance }

    public func floorLabel(_ floorId: UUID?) -> String? {
        guard let floorId else { return nil }
        return place?.floors.first { $0.id == floorId }?.label
    }

    // MARK: Start

    public func start() async {
        async let me: CurrentUser? = try? capture.currentUser()
        async let detail: Void = loadScan()
        user = await me
        await detail
        if fix == nil { await locate() } else if let fix { await loadNearby(around: fix.coordinate) }
    }

    public func locate() async {
        location = .locating
        switch await locationProvider.currentFix() {
        case .fix(let fix):
            location = .located(fix)
            await loadNearby(around: fix.coordinate)
        case .denied:
            location = .denied
        case .unavailable:
            location = .unavailable
        }
    }

    /// Location off or unavailable: the spot picked on the map stands in for the fix (`map_pin`).
    public func useMapSpot(_ coordinate: Coordinate) async {
        location = .located(LocationFix(coordinate: coordinate, accuracyM: nil))
        pinSource = .mapPin
        await loadNearby(around: coordinate)
    }

    public func loadNearby(around center: Coordinate) async {
        loadingPlaces = true
        defer { loadingPlaces = false }
        do {
            let near = try await capture.nearbyPlaces(in: GeoMath.boundingBox(around: center, radiusMeters: Self.nearbyRadiusM))
            let wide = (try? await capture.nearbyPlaces(in: GeoMath.boundingBox(around: center, radiusMeters: Self.furtherRadiusM))) ?? []
            let nearIds = Set(near.map(\.id))
            nearby = near.sorted { GeoMath.distanceMeters(center, $0.location) < GeoMath.distanceMeters(center, $1.location) }
            further = Array(wide.filter { !nearIds.contains($0.id) }
                .sorted { GeoMath.distanceMeters(center, $0.location) < GeoMath.distanceMeters(center, $1.location) }
                .prefix(5))
            placesError = nil
        } catch {
            placesError = CaptureText.message(error)
        }
    }

    public func distance(to place: PlaceSummary) -> Double? {
        fix.map { GeoMath.distanceMeters($0.coordinate, place.location) }
    }

    // MARK: Place

    public func choosePlace(id: UUID) async {
        do {
            place = try await capture.place(id: id)
            checkpoint = nil
            duplicates = nil
            path = [.checkpoint]
        } catch {
            placesError = CaptureText.message(error)
        }
    }

    public func beginAddPlace() {
        if let fix {
            pin = fix.coordinate
            pinAccuracyM = fix.accuracyM
            if pinSource != .mapPin { pinSource = fix.accuracyM == nil ? .mapPin : .gpsCapture }
        }
        formError = nil
        path = [.addPlace]
    }

    /// The contributor dragged the map under the pin: the pin is now theirs (`map_pin`).
    public func movePin(to coordinate: Coordinate) {
        if let pin, GeoMath.distanceMeters(pin, coordinate) < 0.5 { return }
        pin = coordinate
        pinSource = .mapPin
    }

    /// VoiceOver alternative to dragging: nudge the pin by `metres` north/east.
    public func nudgePin(northMeters: Double, eastMeters: Double) {
        guard let pin else { return }
        let dLat = northMeters / 111_320
        let dLon = eastMeters / (111_320 * max(cos(pin.lat * .pi / 180), 0.01))
        movePin(to: Coordinate(lat: pin.lat + dLat, lon: pin.lon + dLon))
    }

    public func resetPinToFix() {
        guard let fix else { return }
        pin = fix.coordinate
        pinAccuracyM = fix.accuracyM
        pinSource = fix.accuracyM == nil ? .mapPin : .gpsCapture
    }

    public func linkApplePlace(id: String?, displayName: String?) {
        applePlaceID = id
        applePlaceDisplayName = id == nil ? nil : displayName
    }

    public var canCreatePlace: Bool {
        !newPlaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pin != nil && !creatingPlace
    }

    public func createPlace(confirmNotDuplicate: Bool = false) async {
        guard let pin, canCreatePlace || confirmNotDuplicate else { return }
        creatingPlace = true
        defer { creatingPlace = false }
        do {
            let created = try await capture.createPlace(NewPlace(
                name: newPlaceName, category: newPlaceCategory, location: pin,
                accuracyM: pinSource == .gpsCapture ? pinAccuracyM : nil, source: pinSource,
                applePlaceID: applePlaceID, confirmNotDuplicate: confirmNotDuplicate
            ))
            duplicates = nil
            place = created
            checkpoint = nil
            formError = nil
            path = [.checkpoint]
        } catch PlaceWriteError.possibleDuplicate(let candidates) {
            duplicates = candidates
        } catch let error as DomainError where error.isForbidden {
            needsInvite = true
            formError = C("Only contributors can add places. Your findings stay saved privately.")
        } catch {
            formError = CaptureText.message(error)
        }
    }

    // MARK: Checkpoint

    public func chooseCheckpoint(_ checkpoint: Checkpoint) {
        self.checkpoint = checkpoint
        path.append(checkpoint.type == .entrance ? .stepFree : stepAfterEntrance)
    }

    public func createCheckpoint(_ new: NewCheckpoint) async -> Bool {
        guard let place else { return false }
        creatingCheckpoint = true
        defer { creatingCheckpoint = false }
        var new = new
        if new.location == nil, let fix, fix.accuracyM != nil { new.location = fix }
        do {
            let created = try await capture.createCheckpoint(placeId: place.id, new)
            self.place = (try? await capture.place(id: place.id)) ?? place
            formError = nil
            chooseCheckpoint(created)
            return true
        } catch PlaceWriteError.checkpointCreationUnavailable {
            checkpointCreationUnavailable = true
            formError = C("Can't create checkpoints yet. Choose an existing one.")
        } catch let error as DomainError where error.isForbidden {
            needsInvite = true
            formError = C("Only contributors can add checkpoints. Have an invite code?")
        } catch {
            formError = CaptureText.message(error)
        }
        return false
    }

    // MARK: Entrance question

    /// "Not sure" sends nothing. Yes/No are a person's statement (`stepFreeRoute` / `via`, human only).
    public func answerStepFree(_ answer: StepFreeAnswer) async {
        guard answer != .notSure else {
            stepFreeSaved = .notSure
            path.append(stepAfterEntrance)
            return
        }
        var attributes = FindingAttributes()
        switch answer {
        case .yes(let via): attributes.stepFreeRoute = .yes; attributes.via = via
        case .no: attributes.stepFreeRoute = .no
        case .notSure: break
        }
        do {
            if let entrance = scan?.findings.first(where: { $0.featureType == .entrance && $0.reviewState != .rejected && $0.publicationState != .published }) {
                var merged = entrance.attributes
                merged.stepFreeRoute = attributes.stepFreeRoute
                merged.via = attributes.via
                _ = try await lens.review(findingId: entrance.id, ReviewRequest(
                    action: .correct, featureType: .entrance, attributes: merged.restricted(to: .entrance),
                    placeId: place?.id, checkpointId: checkpoint?.id
                ))
            } else {
                _ = try await lens.addManualFinding(scanId: draft.scanId, ManualFinding(
                    featureType: .entrance, attributes: attributes, placeId: place?.id, checkpointId: checkpoint?.id
                ))
            }
            stepFreeSaved = answer
            formError = nil
            await loadScan()
            path.append(stepAfterEntrance)
        } catch {
            formError = CaptureText.message(error)
        }
    }

    // MARK: Review and publish

    public func loadScan() async {
        do {
            let detail = try await lens.scan(id: draft.scanId)
            let firstLoad = scan == nil
            scan = detail
            scanError = nil
            // Evidence photos are opt-in until on-device face blur exists (founder decision 2026-11-27).
            if firstLoad { includedMediaIds = [] }
        } catch {
            scanError = CaptureText.message(error)
        }
    }

    public var canPublish: Bool {
        place != nil && !publishable.isEmpty && attestation.isComplete && !publishing
    }

    public func publish() async {
        guard let place, canPublish else { return }
        publishing = true
        defer { publishing = false }
        let mediaIds = evidenceFrames.map(\.mediaId).filter { includedMediaIds.contains($0) }
        do {
            let result = try await lens.publish(PublishRequest(
                scanId: draft.scanId, observationIds: publishable.map(\.id), mediaIds: mediaIds,
                placeId: place.id, checkpointId: checkpoint?.id, attestation: attestation
            ))
            outcome = .published(result)
            publishError = nil
            path.append(.done)
        } catch let error as DomainError where error.isForbidden {
            // Guests: everything stays private on the server (04 §5.7 "Save privately").
            needsInvite = true
            outcome = .savedPrivately
            publishError = nil
            path.append(.done)
        } catch {
            publishError = CaptureText.message(error)
        }
    }

    /// Guest path without calling publish: the findings already are private on the server.
    public func savePrivately() {
        outcome = .savedPrivately
        path.append(.done)
    }

    /// "Have an invite code?" → contributor.
    public func redeemInvite(code: String, handle: String) async -> String? {
        do {
            user = try await capture.redeemInvite(code: code, displayHandle: handle)
            needsInvite = !isContributor
            if outcome == .savedPrivately, isContributor {
                outcome = nil
                if path.last == .done { path.removeLast() }
            }
            return nil
        } catch DomainError.notFound {
            return C("This invite code isn't valid.")
        } catch DomainError.server(let code, _, _) where code == "conflict" {
            return C("This name is already taken. Try another.")
        } catch DomainError.server(let code, _, _) where code == "validation_failed" {
            return C("Use 3–32 lowercase letters, digits or dashes for the name.")
        } catch {
            return CaptureText.message(error)
        }
    }

    public func finding(_ id: UUID) -> Finding? { scan?.findings.first { $0.id == id } }
}
