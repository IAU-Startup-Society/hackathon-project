import Foundation

// Checkpoint connections (P04-T11, 07 §4.5, 06 §4.3). A connection only says that two checkpoints of a place are
// linked and how (`mode`); whether the way is usable for someone comes only from observations on it — never from the
// connection itself (09 §6.4).

/// How two checkpoints are linked (contracts `CONNECTION_MODES`). The wire value `unknown` is `.notSure`.
public enum ConnectionMode: OpenEnum, CaseIterable {
    case walkway, door, ramp, stairs, elevator, platformLift, escalator, notSure
    case unknown(String)

    public static let allCases: [ConnectionMode] = known.map(\.0)

    private static let known: [(ConnectionMode, String)] = [
        (.walkway, "walkway"), (.door, "door"), (.ramp, "ramp"), (.stairs, "stairs"), (.elevator, "elevator"),
        (.platformLift, "platform_lift"), (.escalator, "escalator"), (.notSure, "unknown"),
    ]

    public static func make(rawValue: String) -> ConnectionMode { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `CheckpointConnection`.
public struct CheckpointConnection: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var placeID: UUID
    public var fromCheckpointID: UUID
    public var toCheckpointID: UUID
    public var mode: ConnectionMode
    public var isBidirectional: Bool
    public var note: String?

    public init(
        id: UUID, placeID: UUID, fromCheckpointID: UUID, toCheckpointID: UUID, mode: ConnectionMode,
        isBidirectional: Bool, note: String? = nil
    ) {
        self.id = id
        self.placeID = placeID
        self.fromCheckpointID = fromCheckpointID
        self.toCheckpointID = toCheckpointID
        self.mode = mode
        self.isBidirectional = isBidirectional
        self.note = note
    }

    /// The checkpoint at the other end, seen from `checkpointID` (nil if the connection does not touch it).
    public func otherEnd(from checkpointID: UUID) -> UUID? {
        if fromCheckpointID == checkpointID { return toCheckpointID }
        if toCheckpointID == checkpointID { return fromCheckpointID }
        return nil
    }

    /// Whether the connection touches both checkpoints (either way round).
    public func links(_ a: UUID, _ b: UUID) -> Bool {
        (fromCheckpointID == a && toCheckpointID == b) || (fromCheckpointID == b && toCheckpointID == a)
    }
}

/// Direction of a new connection, from the point of view of the checkpoint being captured.
public enum ConnectionDirection: String, CaseIterable, Hashable, Sendable {
    /// You can go either way (`isBidirectional = true`).
    case bothWays
    /// Only from here to the other checkpoint (e.g. a one-way door).
    case fromHereOnly
    /// Only from the other checkpoint to here.
    case toHereOnly
}

/// `POST /v1/places/{id}/connections`.
public struct NewConnection: Hashable, Sendable {
    public var fromCheckpointID: UUID
    public var toCheckpointID: UUID
    public var mode: ConnectionMode
    public var isBidirectional: Bool
    public var note: String?

    public init(fromCheckpointID: UUID, toCheckpointID: UUID, mode: ConnectionMode, isBidirectional: Bool = true, note: String? = nil) {
        self.fromCheckpointID = fromCheckpointID
        self.toCheckpointID = toCheckpointID
        self.mode = mode
        self.isBidirectional = isBidirectional
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = trimmed.flatMap { $0.isEmpty ? nil : String($0.prefix(500)) }
    }

    /// A connection between `here` and `other` in the chosen direction.
    public init(here: UUID, other: UUID, mode: ConnectionMode, direction: ConnectionDirection, note: String? = nil) {
        switch direction {
        case .bothWays: self.init(fromCheckpointID: here, toCheckpointID: other, mode: mode, isBidirectional: true, note: note)
        case .fromHereOnly: self.init(fromCheckpointID: here, toCheckpointID: other, mode: mode, isBidirectional: false, note: note)
        case .toHereOnly: self.init(fromCheckpointID: other, toCheckpointID: here, mode: mode, isBidirectional: false, note: note)
        }
    }
}

/// Connections between checkpoints of a place.
///
/// Errors (`DomainError`): `.server(code: "forbidden")` for guests/viewers; `.server(code: "conflict")` when the
/// connection already exists; `.notFound` when a checkpoint is not an active checkpoint of the place;
/// `.server(code: "validation_failed")` when both ends are the same checkpoint.
public protocol ConnectionsService: Sendable {
    func connections(placeID: UUID) async throws -> [CheckpointConnection]
    func createConnection(placeID: UUID, _ connection: NewConnection) async throws -> CheckpointConnection
}
