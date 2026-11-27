import Foundation

/// Recorded demo data for Lens and the capture flow. Everything here is fixture data: `isFixture == true`, shown
/// with the "Recorded demo result" badge, and never publishable to a real place.
public enum LensFixtures {
    /// A recorded fixture analysis: stairs with a handrail and a door. Boxes match the synthetic fixture image
    /// "entrance" drawn by LensFeature (`FixtureScene.entrance`).
    public static func entranceAnalysis(frameId: UUID = UUID(), latencyMs: Int = 412) -> AnalysisResult {
        AnalysisResult(
            frameId: frameId,
            analysisId: UUID(),
            status: .succeeded,
            provider: .fixture,
            model: "fixture-v1",
            promptVersion: "kf-2026.11-1",
            isFixture: true,
            latencyMs: latencyMs,
            sceneType: "building_entrance",
            sceneQuality: .good,
            findings: [
                Finding(
                    id: UUID(), featureType: .stairs, visibility: .clearlyVisible,
                    region: RegionBox(x0: 0.22, y0: 0.58, x1: 0.78, y1: 0.95),
                    attributes: FindingAttributes(visibleStepCount: 4, allStepsVisible: true, handrailLeft: .present, handrailRight: .notVisible),
                    limitations: [], origin: .aiSuggested, reviewState: .suggested, isFixture: true, evidenceFrameId: frameId
                ),
                Finding(
                    id: UUID(), featureType: .handrail, visibility: .partiallyVisible,
                    region: RegionBox(x0: 0.12, y0: 0.50, x1: 0.24, y1: 0.92),
                    attributes: FindingAttributes(sides: .left),
                    limitations: [.partiallyOutOfFrame], origin: .aiSuggested, reviewState: .suggested, isFixture: true, evidenceFrameId: frameId
                ),
                Finding(
                    id: UUID(), featureType: .door, visibility: .clearlyVisible,
                    region: RegionBox(x0: 0.38, y0: 0.20, x1: 0.62, y1: 0.58),
                    attributes: FindingAttributes(doorOperation: .manualSwing),
                    limitations: [.scaleNotDeterminable], origin: .aiSuggested, reviewState: .suggested, isFixture: true, evidenceFrameId: frameId
                ),
            ],
            notSeenInFrame: [.ramp, .elevator, .seating],
            notices: [.absenceNotDeterminable, .aiSuggestionsNeedConfirmation]
        )
    }

    public static let demoUser = CurrentUser(
        id: UUID(uuidString: "00000000-0000-7000-8000-0000000000e1")!, kind: "guest", role: .viewer
    )
    public static let demoContributor = CurrentUser(
        id: UUID(uuidString: "00000000-0000-7000-8000-0000000000e2")!, kind: "invite", role: .contributor, displayHandle: "demo-contributor"
    )
}

/// In-memory `LensService` for previews, tests and the fixture app shell.
public actor FakeLensService: LensService {
    public enum AnalyzeBehavior: Sendable {
        case fixture
        case succeed(AnalysisResult)
        case fail(DomainError)
    }

    public private(set) var provider: AIProvider
    private var analyzeBehavior: AnalyzeBehavior
    private let delay: Duration
    private var role: UserRole
    private var fixturePlaceIDs: Set<UUID>
    private var findings: [UUID: Finding] = [:]
    private var frames: [UUID: ScanFrame] = [:]
    private var scanIds: [UUID] = []

    public private(set) var analyzeCount = 0
    public private(set) var createdScans: [NewScan] = []
    public private(set) var uploads: [FrameUpload] = []
    public private(set) var reviews: [(UUID, ReviewRequest)] = []
    public private(set) var anchors: [AnchorPlacementRecord] = []
    public private(set) var publishRequests: [PublishRequest] = []
    public private(set) var manualFindings: [ManualFinding] = []

    public init(
        provider: AIProvider = .fixture, analyze: AnalyzeBehavior = .fixture, delay: Duration = .zero,
        role: UserRole = .viewer, fixturePlaceIDs: Set<UUID> = [FixtureData.fixturePlaceID]
    ) {
        self.provider = provider
        self.analyzeBehavior = analyze
        self.delay = delay
        self.role = role
        self.fixturePlaceIDs = fixturePlaceIDs
    }

    public func setAnalyzeBehavior(_ behavior: AnalyzeBehavior) { analyzeBehavior = behavior }
    public func setRole(_ role: UserRole) { self.role = role }

    public func aiProvider() async throws -> AIProvider { provider }

    public func createScan(_ scan: NewScan) async throws -> ScanHandle {
        createdScans.append(scan)
        let id = UUID()
        scanIds.append(id)
        return ScanHandle(id: id, retentionUntil: .now.addingTimeInterval(7 * 86400))
    }

    public func analyze(scanId: UUID, frame: FrameUpload) async throws -> AnalysisResult {
        analyzeCount += 1
        uploads.append(frame)
        if delay > .zero { try await Task.sleep(for: delay) }
        try Task.checkCancellation()
        let result: AnalysisResult
        switch analyzeBehavior {
        case .fixture: result = LensFixtures.entranceAnalysis()
        case .succeed(let r): result = r
        case .fail(let error): throw error
        }
        let frame = ScanFrame(
            id: result.frameId, clientFrameId: frame.meta.clientFrameId, mediaId: UUID(), capturedAt: frame.meta.capturedAt,
            imageWidth: frame.meta.imageWidth, imageHeight: frame.meta.imageHeight, isFixture: result.isFixture
        )
        frames[frame.id] = frame
        for finding in result.findings { findings[finding.id] = finding }
        return result
    }

    public func scan(id: UUID) async throws -> ScanDetail {
        guard scanIds.contains(id) else { throw DomainError.notFound }
        return ScanDetail(
            id: id, placeId: nil, checkpointId: nil, status: "open", retentionUntil: .now.addingTimeInterval(7 * 86400),
            frames: Array(frames.values).sorted { $0.capturedAt < $1.capturedAt },
            findings: Array(findings.values).sorted { $0.id.uuidString < $1.id.uuidString }
        )
    }

    public func addManualFinding(scanId: UUID, _ manual: ManualFinding) async throws -> Finding {
        manualFindings.append(manual)
        let finding = Finding(
            id: UUID(), featureType: manual.featureType, region: manual.region, attributes: manual.attributes,
            origin: .manual, reviewState: .confirmed, isFixture: false, evidenceFrameId: manual.evidenceFrameId,
            placeId: manual.placeId, checkpointId: manual.checkpointId
        )
        findings[finding.id] = finding
        return finding
    }

    public func review(findingId: UUID, _ request: ReviewRequest) async throws -> Finding {
        reviews.append((findingId, request))
        guard var finding = findings[findingId] else { throw DomainError.notFound }
        guard finding.publicationState != .published else {
            throw DomainError.server(code: "conflict", retryable: false, requestId: nil)
        }
        switch request.action {
        case .confirm: finding.reviewState = .confirmed
        case .reject: finding.reviewState = .rejected
        case .correct:
            finding.reviewState = .corrected
            if let type = request.featureType { finding.featureType = type }
            if let attributes = request.attributes { finding.attributes = attributes }
        }
        if let placeId = request.placeId { finding.placeId = placeId }
        if let checkpointId = request.checkpointId { finding.checkpointId = checkpointId }
        findings[findingId] = finding
        return finding
    }

    public func recordAnchor(_ record: AnchorPlacementRecord) async throws {
        anchors.append(record)
    }

    public func publish(_ request: PublishRequest) async throws -> PublishResult {
        publishRequests.append(request)
        guard [.contributor, .verifier, .moderator, .admin].contains(role) else {
            throw DomainError.server(code: "forbidden", retryable: false, requestId: nil)
        }
        var published: [UUID] = []
        var skipped: [PublishSkip] = []
        for id in request.observationIds {
            guard var finding = findings[id] else { skipped.append(.init(id: id, code: .notFound)); continue }
            if finding.publicationState == .published { skipped.append(.init(id: id, code: .alreadyPublished)); continue }
            if finding.reviewState == .rejected { skipped.append(.init(id: id, code: .rejected)); continue }
            if !finding.reviewState.isConfirmed { skipped.append(.init(id: id, code: .notReviewed)); continue }
            guard let placeId = finding.placeId ?? request.placeId else { skipped.append(.init(id: id, code: .noPlace)); continue }
            if finding.isFixture && !fixturePlaceIDs.contains(placeId) { skipped.append(.init(id: id, code: .fixtureData)); continue }
            finding.publicationState = .published
            finding.placeId = placeId
            findings[id] = finding
            published.append(id)
        }
        return PublishResult(published: published, skipped: skipped, publishedMediaIds: published.isEmpty ? [] : request.mediaIds)
    }
}

/// In-memory `CaptureService`. Starts as a guest unless told otherwise; invite code `DEMO-INVITE` upgrades it.
public actor FakeCaptureService: CaptureService {
    public enum CheckpointBehavior: Sendable { case create, unavailable }

    private var user: CurrentUser
    private var places: [UUID: PlaceDetail]
    private let checkpointBehavior: CheckpointBehavior
    private let duplicateRadiusM: Double
    public private(set) var createdPlaces: [NewPlace] = []
    public private(set) var createdCheckpoints: [NewCheckpoint] = []
    public private(set) var requestedAreas: [BoundingBox] = []

    public init(
        user: CurrentUser = LensFixtures.demoUser,
        places: [PlaceDetail] = FixtureData.details,
        checkpoints: CheckpointBehavior = .create,
        duplicateRadiusM: Double = 75
    ) {
        self.user = user
        self.places = Dictionary(uniqueKeysWithValues: places.map { ($0.id, $0) })
        self.checkpointBehavior = checkpoints
        self.duplicateRadiusM = duplicateRadiusM
    }

    public func currentUser() async throws -> CurrentUser { user }

    public func redeemInvite(code: String, displayHandle: String) async throws -> CurrentUser {
        guard code == "DEMO-INVITE" else { throw DomainError.notFound }
        user = CurrentUser(id: user.id, kind: "invite", role: .contributor, displayHandle: displayHandle)
        return user
    }

    public func nearbyPlaces(in area: BoundingBox) async throws -> [PlaceSummary] {
        requestedAreas.append(area)
        return places.values
            .filter { $0.location.lon >= area.minLon && $0.location.lon <= area.maxLon && $0.location.lat >= area.minLat && $0.location.lat <= area.maxLat }
            .map { PlaceSummary(id: $0.id, name: $0.name, category: $0.category, location: $0.location, isFixture: $0.isFixture) }
            .sorted { $0.name < $1.name }
    }

    public func place(id: UUID) async throws -> PlaceDetail {
        guard let place = places[id] else { throw DomainError.notFound }
        return place
    }

    public func createPlace(_ new: NewPlace) async throws -> PlaceDetail {
        createdPlaces.append(new)
        guard [.contributor, .verifier, .moderator, .admin].contains(user.role) else {
            throw DomainError.server(code: "forbidden", retryable: false, requestId: nil)
        }
        if !new.confirmNotDuplicate {
            let near = places.values.compactMap { place -> DuplicateCandidate? in
                let d = GeoMath.distanceMeters(place.location, new.location)
                guard d <= duplicateRadiusM else { return nil }
                return DuplicateCandidate(id: place.id, name: place.name, category: place.category, location: place.location, distanceM: d)
            }
            if !near.isEmpty { throw PlaceWriteError.possibleDuplicate(near.sorted { $0.distanceM < $1.distanceM }) }
        }
        let place = PlaceDetail(id: UUID(), name: new.name, category: new.category, location: new.location, isFixture: false)
        places[place.id] = place
        return place
    }

    public func createCheckpoint(placeId: UUID, _ new: NewCheckpoint) async throws -> Checkpoint {
        createdCheckpoints.append(new)
        guard checkpointBehavior == .create else { throw PlaceWriteError.checkpointCreationUnavailable }
        guard var place = places[placeId] else { throw DomainError.notFound }
        var floorId = place.floors.first { $0.levelIndex == (new.floorLevelIndex ?? 0) }?.id
        if floorId == nil, let level = new.floorLevelIndex {
            let floor = Floor(id: UUID(), levelIndex: level, label: new.floorLabel ?? "\(level)")
            place.floors.append(floor)
            floorId = floor.id
        }
        let checkpoint = Checkpoint(
            id: UUID(), type: new.type, name: new.name, floorId: floorId, isPrimaryEntrance: new.isPrimaryEntrance,
            onMainRoute: new.onMainRoute, location: new.location?.coordinate, isFixture: place.isFixture
        )
        place.checkpoints.append(checkpoint)
        places[placeId] = place
        return checkpoint
    }
}

/// Small spherical-earth helpers for nearby queries (accuracy is ample at 150 m).
public enum GeoMath {
    static let earthRadius = 6_371_000.0

    public static func distanceMeters(_ a: Coordinate, _ b: Coordinate) -> Double {
        let dLat = (b.lat - a.lat) * .pi / 180, dLon = (b.lon - a.lon) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(a.lat * .pi / 180) * cos(b.lat * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h)))
    }

    /// Box of ±`radius` metres around `center` (longitude first when serialised, as the API expects).
    public static func boundingBox(around center: Coordinate, radiusMeters radius: Double) -> BoundingBox {
        let dLat = radius / earthRadius * 180 / .pi
        let dLon = radius / (earthRadius * max(cos(center.lat * .pi / 180), 0.01)) * 180 / .pi
        return BoundingBox(
            minLon: max(-180, center.lon - dLon), minLat: max(-90, center.lat - dLat),
            maxLon: min(180, center.lon + dLon), maxLat: min(90, center.lat + dLat)
        )
    }
}
