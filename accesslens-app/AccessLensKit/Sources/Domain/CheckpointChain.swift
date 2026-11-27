import Foundation

// Linear chain view (P05-T06, `GET /v1/places/{id}/chain`): the checkpoints of a place in breadth-first order from
// the entrance, following checkpoint connections. A link only records how two spots are connected, never whether
// the way is usable for someone (09 §6.4). Facts are the general place-detail facts — never personalised.

/// `ChainCheckpoint`: a checkpoint with its floor label and its general facts.
public struct ChainCheckpoint: Codable, Hashable, Sendable {
    public var checkpoint: Checkpoint
    public var floorLabel: String?
    public var facts: [PlaceFact]

    public init(checkpoint: Checkpoint, floorLabel: String? = nil, facts: [PlaceFact] = []) {
        self.checkpoint = checkpoint
        self.floorLabel = floorLabel
        self.facts = facts
    }
}

/// `ChainStep`: one checkpoint in order and the link it was reached by (`nil` for the start).
public struct ChainStep: Codable, Hashable, Sendable, Identifiable {
    public struct Via: Codable, Hashable, Sendable {
        public var connectionID: UUID
        /// The earlier step this one is linked from (not always the previous step in the list).
        public var fromCheckpointID: UUID
        public var mode: ConnectionMode

        public init(connectionID: UUID, fromCheckpointID: UUID, mode: ConnectionMode) {
            self.connectionID = connectionID
            self.fromCheckpointID = fromCheckpointID
            self.mode = mode
        }
    }

    /// 1-based.
    public var position: Int
    public var item: ChainCheckpoint
    public var via: Via?

    public var id: UUID { item.checkpoint.id }

    public init(position: Int, item: ChainCheckpoint, via: Via? = nil) {
        self.position = position
        self.item = item
        self.via = via
    }
}

/// `CheckpointChain`.
public struct CheckpointChain: Codable, Hashable, Sendable {
    public var placeID: UUID
    /// Primary entrance, else the first entrance; nil when the place has no entrance checkpoint.
    public var startCheckpointID: UUID?
    public var steps: [ChainStep]
    /// Checkpoints not linked to the start through any connection.
    public var unreached: [ChainCheckpoint]
    public var isFixture: Bool
    public var factsAsOf: Date?

    public init(
        placeID: UUID, startCheckpointID: UUID?, steps: [ChainStep], unreached: [ChainCheckpoint] = [], isFixture: Bool,
        factsAsOf: Date? = nil
    ) {
        self.placeID = placeID
        self.startCheckpointID = startCheckpointID
        self.steps = steps
        self.unreached = unreached
        self.isFixture = isFixture
        self.factsAsOf = factsAsOf
    }

    /// Whether there is anything to show: at least one link from the start.
    public var hasLinks: Bool { steps.count > 1 }

    /// Name of the step `via` comes from, when that is not simply the previous step.
    public func linkedFromName(_ step: ChainStep) -> String? {
        guard let via = step.via, step.position > 1 else { return nil }
        let previous = steps.first { $0.position == step.position - 1 }
        if previous?.id == via.fromCheckpointID { return nil }
        return steps.first { $0.id == via.fromCheckpointID }?.item.checkpoint.name
    }
}

/// Linear chain of a place. Errors (`DomainError`): `.notFound` for an unknown or hidden place.
public protocol CheckpointChainService: Sendable {
    func chain(placeID: UUID) async throws -> CheckpointChain
}

/// In-memory `CheckpointChainService` for previews and tests. Unknown places get an empty chain (nothing shown).
public actor FakeCheckpointChainService: CheckpointChainService {
    private var chains: [UUID: CheckpointChain]
    private var failure: DomainError?
    public private(set) var requests: [UUID] = []

    public init(chains: [CheckpointChain] = []) {
        self.chains = Dictionary(chains.map { ($0.placeID, $0) }, uniquingKeysWith: { _, last in last })
    }

    /// Every following call fails with `error` (nil clears it).
    public func setFailure(_ error: DomainError?) { failure = error }

    public func chain(placeID: UUID) async throws -> CheckpointChain {
        requests.append(placeID)
        if let failure { throw failure }
        return chains[placeID] ?? CheckpointChain(placeID: placeID, startCheckpointID: nil, steps: [], isFixture: false)
    }
}
