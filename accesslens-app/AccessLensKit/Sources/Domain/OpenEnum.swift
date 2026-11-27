/// Enums from the API are `lower_snake_case` strings and clients must tolerate unknown values (07 §2).
/// Conforming types decode any unrecognised string into `.unknown(raw)` instead of failing.
///
/// Deliberately *not* `RawRepresentable`: the standard library's `RawRepresentable` `==`/`hash` would call
/// `rawValue`, which itself compares cases — infinite recursion. Equality is the synthesized enum equality.
public protocol OpenEnum: Codable, Hashable, Sendable {
    var rawValue: String { get }
    static func make(rawValue: String) -> Self
}

extension OpenEnum {
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self.make(rawValue: raw)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
