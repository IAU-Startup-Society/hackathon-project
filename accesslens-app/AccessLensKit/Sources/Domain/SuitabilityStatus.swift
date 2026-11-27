/// Overall personal status (08 §7.4). Codes are UPPER_SNAKE_CASE in the engine contract.
public enum SuitabilityStatus: OpenEnum {
    case meetsMustHaves
    case meetsMustHavesWithGaps
    case cannotConfirm
    case barrier
    case noMustHavesSet
    case noData
    case unknown(String)

    private static let known: [(SuitabilityStatus, String)] = [
        (.meetsMustHaves, "MEETS_MUST_HAVES"), (.meetsMustHavesWithGaps, "MEETS_MUST_HAVES_WITH_GAPS"),
        (.cannotConfirm, "CANNOT_CONFIRM"), (.barrier, "BARRIER"),
        (.noMustHavesSet, "NO_MUST_HAVES_SET"), (.noData, "NO_DATA"),
    ]

    public static func make(rawValue: String) -> SuitabilityStatus {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public struct SuitabilitySummary: Codable, Hashable, Sendable {
    public struct Coverage: Codable, Hashable, Sendable {
        public var known: Int
        public var applicable: Int
        public init(known: Int, applicable: Int) {
            self.known = known
            self.applicable = applicable
        }
    }

    public var status: SuitabilityStatus
    public var coverage: Coverage?
    /// The one most important reason (08 §10, §14 E14); nil when every applicable need is satisfied.
    public var lead: SuitabilityLead?

    public init(status: SuitabilityStatus, coverage: Coverage? = nil, lead: SuitabilityLead? = nil) {
        self.status = status
        self.coverage = coverage
        self.lead = lead
    }
}
