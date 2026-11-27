import Foundation

/// In-memory `ObservationFactsService` for previews, tests and the fixture app shell. Mirrors the server's rules:
/// guests can measure only their own drafts, contributors verify only others' published observations, one verdict
/// of each kind per person, `resolved` only for obstructions.
public actor FakeObservationFactsService: ObservationFactsService {
    public struct Observation: Sendable {
        public var featureType: FeatureType
        public var isPublished: Bool
        public var isOwn: Bool

        public init(featureType: FeatureType, isPublished: Bool, isOwn: Bool) {
            self.featureType = featureType
            self.isPublished = isPublished
            self.isOwn = isOwn
        }
    }

    private var user: CurrentUser
    private var observations: [UUID: Observation]
    /// Unknown observation ids are treated as someone else's published observation of `defaultFeatureType`
    /// (so fixture facts and Lens findings work without setup), unless `strict` is set.
    private let strict: Bool
    private let defaultFeatureType: FeatureType?
    private var failure: DomainError?
    private var verdicts: Set<String> = []

    public private(set) var measurements: [RecordedMeasurement] = []
    public private(set) var verifications: [(UUID, NewVerification)] = []

    public init(
        user: CurrentUser = LensFixtures.demoUser, observations: [UUID: Observation] = [:], strict: Bool = false,
        defaultFeatureType: FeatureType? = nil
    ) {
        self.user = user
        self.observations = observations
        self.strict = strict
        self.defaultFeatureType = defaultFeatureType
    }

    public func setUser(_ user: CurrentUser) { self.user = user }
    public func setObservation(_ id: UUID, _ observation: Observation) { observations[id] = observation }
    /// Every following call fails with `error` (nil clears it).
    public func setFailure(_ error: DomainError?) { failure = error }

    public func currentUser() async throws -> CurrentUser {
        if let failure { throw failure }
        return user
    }

    private func observation(_ id: UUID) throws -> Observation? {
        if let found = observations[id] { return found }
        if strict { throw DomainError.notFound }
        return nil
    }

    public func addMeasurement(observationID: UUID, _ m: NewMeasurement) async throws -> RecordedMeasurement {
        if let failure { throw failure }
        let obs = try observation(observationID)
        let isOwn = obs?.isOwn ?? true
        let isPublished = obs?.isPublished ?? false
        if !isPublished && !isOwn { throw DomainError.notFound }
        if isPublished && !isOwn && !user.role.isContributor { throw DomainError.server(code: "forbidden", retryable: false, requestId: nil) }
        let type = obs?.featureType ?? defaultFeatureType
        let quantityOK = type.map { MeasurementQuantity.applicable(to: $0).contains(m.quantity) } ?? true
        guard quantityOK, m.quantity.units.contains(m.unit), (0...100_000).contains(m.value) else {
            throw DomainError.server(code: "validation_failed", retryable: false, requestId: nil)
        }
        let recorded = RecordedMeasurement(
            id: UUID(), observationID: observationID, quantity: m.quantity, value: m.value, unit: m.unit, method: m.method,
            uncertainty: m.uncertainty, measuredAt: m.measuredAt ?? .now, usedForResults: m.method.isUsedForResults
        )
        measurements.append(recorded)
        return recorded
    }

    public func verify(observationID: UUID, _ v: NewVerification) async throws -> VerificationReceipt {
        if let failure { throw failure }
        verifications.append((observationID, v))
        guard user.role.isContributor else { throw DomainError.server(code: "forbidden", retryable: false, requestId: nil) }
        let obs = try observation(observationID)
        if let obs, !obs.isPublished { throw DomainError.notFound }
        if obs?.isOwn == true { throw DomainError.server(code: "forbidden", retryable: false, requestId: nil) }
        if v.verdict == .resolved, (obs?.featureType ?? defaultFeatureType) != .obstruction {
            throw DomainError.server(code: "validation_failed", retryable: false, requestId: nil)
        }
        let key = "\(observationID)|\(v.verdict.rawValue)"
        guard !verdicts.contains(key) else { throw DomainError.server(code: "conflict", retryable: false, requestId: nil) }
        verdicts.insert(key)
        let confirmed = verdicts.contains("\(observationID)|confirm")
        return VerificationReceipt(
            id: UUID(), observationID: observationID, verdict: v.verdict, createdAt: .now,
            verificationLevel: confirmed ? .communityCorroborated : .contributorConfirmed
        )
    }
}

/// In-memory `ConnectionsService`: contributors only, no duplicates, both ends must be checkpoints of the place.
public actor FakeConnectionsService: ConnectionsService {
    private var role: UserRole
    private var checkpointsByPlace: [UUID: Set<UUID>]
    private var stored: [UUID: [CheckpointConnection]]
    private var failure: DomainError?
    public private(set) var created: [NewConnection] = []

    /// - Parameter places: known places; their checkpoints are the valid ends. Unknown places accept any checkpoint.
    public init(role: UserRole = .contributor, places: [PlaceDetail] = FixtureData.details, connections: [CheckpointConnection] = []) {
        self.role = role
        checkpointsByPlace = Dictionary(uniqueKeysWithValues: places.map { ($0.id, Set($0.checkpoints.map(\.id))) })
        stored = Dictionary(grouping: connections, by: \.placeID)
    }

    public func setRole(_ role: UserRole) { self.role = role }
    public func setFailure(_ error: DomainError?) { failure = error }

    public func connections(placeID: UUID) async throws -> [CheckpointConnection] {
        if let failure { throw failure }
        return stored[placeID] ?? []
    }

    public func createConnection(placeID: UUID, _ new: NewConnection) async throws -> CheckpointConnection {
        if let failure { throw failure }
        created.append(new)
        guard role.isContributor else { throw DomainError.server(code: "forbidden", retryable: false, requestId: nil) }
        guard new.fromCheckpointID != new.toCheckpointID else {
            throw DomainError.server(code: "validation_failed", retryable: false, requestId: nil)
        }
        if let known = checkpointsByPlace[placeID], !(known.contains(new.fromCheckpointID) && known.contains(new.toCheckpointID)) {
            throw DomainError.notFound
        }
        let existing = stored[placeID] ?? []
        if existing.contains(where: { $0.fromCheckpointID == new.fromCheckpointID && $0.toCheckpointID == new.toCheckpointID && $0.mode == new.mode }) {
            throw DomainError.server(code: "conflict", retryable: false, requestId: nil)
        }
        let connection = CheckpointConnection(
            id: UUID(), placeID: placeID, fromCheckpointID: new.fromCheckpointID, toCheckpointID: new.toCheckpointID,
            mode: new.mode, isBidirectional: new.isBidirectional, note: new.note
        )
        stored[placeID, default: []].append(connection)
        return connection
    }

    /// Tests: lets a newly created checkpoint be a valid end.
    public func addCheckpoint(_ id: UUID, toPlace placeID: UUID) {
        checkpointsByPlace[placeID, default: []].insert(id)
    }
}
