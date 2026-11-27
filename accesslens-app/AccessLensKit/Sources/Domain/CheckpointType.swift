/// Checkpoint type registry (06 §4.3 `checkpoints.type`).
public enum CheckpointType: OpenEnum {
    case entrance, lobby, corridor, elevator, stairs, ramp, restroom, room, seatingArea, parking, outdoorPath, other
    case unknown(String)

    private static let known: [(CheckpointType, String)] = [
        (.entrance, "entrance"), (.lobby, "lobby"), (.corridor, "corridor"), (.elevator, "elevator"),
        (.stairs, "stairs"), (.ramp, "ramp"), (.restroom, "restroom"), (.room, "room"),
        (.seatingArea, "seating_area"), (.parking, "parking"), (.outdoorPath, "outdoor_path"), (.other, "other"),
    ]

    public static func make(rawValue: String) -> CheckpointType {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}
