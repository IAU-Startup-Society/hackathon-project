import Foundation

// Needs profile (AccessDNA) model — docs 08 §2–§3. Profiles describe functional needs only: no diagnosis or
// disability category is asked for or stored (08 §1 rule 8). A profile is likely special-category health data
// (10 §4, ADR-014): it stays on the device and is only ever sent as the body of an evaluation request.

/// Catalog requirement id, encoded as `"R01"` … `"R14"` (08 §4). String-backed so a newer catalog's ids
/// survive a round trip through an older app. `CodingKeyRepresentable` makes `[RequirementID: …]` encode as a
/// JSON object keyed by the id (`{"R01": …}`) instead of the default key/value array.
public struct RequirementID: RawRepresentable, Codable, Hashable, Sendable, Comparable, CodingKeyRepresentable,
    CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var codingKey: any CodingKey { Key(stringValue: rawValue) }

    public init?<T: CodingKey>(codingKey: T) { rawValue = codingKey.stringValue }

    public static func < (lhs: RequirementID, rhs: RequirementID) -> Bool { lhs.rawValue < rhs.rawValue }

    public var description: String { rawValue }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public static let r01 = RequirementID("R01")
    public static let r02 = RequirementID("R02")
    public static let r03 = RequirementID("R03")
    public static let r04 = RequirementID("R04")
    public static let r05 = RequirementID("R05")
    public static let r06 = RequirementID("R06")
    public static let r07 = RequirementID("R07")
    public static let r08 = RequirementID("R08")
    public static let r09 = RequirementID("R09")
    public static let r10 = RequirementID("R10")
    public static let r11 = RequirementID("R11")
    public static let r12 = RequirementID("R12")
    public static let r13 = RequirementID("R13")
    public static let r14 = RequirementID("R14")
}

/// Importance of one requirement (08 §2). UI labels: Must-have · Important · Nice to have · Not needed.
public enum Importance: String, Codable, CaseIterable, Sendable {
    case critical, important, preferred, off

    /// Higher is more important; used to order requirements (e.g. on template cards).
    public var rank: Int {
        switch self {
        case .critical: 3
        case .important: 2
        case .preferred: 1
        case .off: 0
        }
    }
}

/// R02 parameter: which handrail sides the user needs on entrance steps.
public enum HandrailSidesRequirement: String, Codable, CaseIterable, Sendable {
    case any, both
}

/// Door operations a profile can accept (R05 `acceptedEntryDoorOperations`). Same raw values as the observation
/// vocabulary (`DoorOperation` in Lens.swift) minus `unclear`, plus `no_door`.
public enum AcceptedDoorOperation: String, Codable, CaseIterable, Sendable {
    case automaticSliding = "automatic_sliding"
    case automaticSwing = "automatic_swing"
    case poweredButton = "powered_button"
    case manualSwing = "manual_swing"
    case manualSliding = "manual_sliding"
    case revolving
    case noDoor = "no_door"

    /// Template default: every operation except revolving (08 §3 example, R05 "not revolving-only").
    public static let templateDefault: [AcceptedDoorOperation] = allCases.filter { $0 != .revolving }
}

/// Global parameters of a profile (08 §3). `nil` means "not set yet": the dependent requirements stay inactive
/// until the user fills it in (see `ProfileParameterKey.dependentRequirements`).
public struct ProfileParameters: Codable, Hashable, Sendable {
    public var maxSteps: Int?
    public var aidClearWidthCm: Double?
    public var maxRampSlopePercent: Double?
    public var handrailSides: HandrailSidesRequirement?
    /// Raw door-operation values (`AcceptedDoorOperation.rawValue`), kept as strings so unknown future values survive.
    public var acceptedEntryDoorOperations: [String]?
    public var turningDiameterCm: Double?

    public init(
        maxSteps: Int? = nil, aidClearWidthCm: Double? = nil, maxRampSlopePercent: Double? = nil,
        handrailSides: HandrailSidesRequirement? = nil, acceptedEntryDoorOperations: [String]? = nil,
        turningDiameterCm: Double? = nil
    ) {
        self.maxSteps = maxSteps
        self.aidClearWidthCm = aidClearWidthCm
        self.maxRampSlopePercent = maxRampSlopePercent
        self.handrailSides = handrailSides
        self.acceptedEntryDoorOperations = acceptedEntryDoorOperations
        self.turningDiameterCm = turningDiameterCm
    }

    private enum CodingKeys: String, CodingKey {
        case maxSteps, aidClearWidthCm, maxRampSlopePercent, handrailSides, acceptedEntryDoorOperations, turningDiameterCm
    }

    // Unset parameters are sent as explicit `null` ("parameters left null", 08 §3), not omitted.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(maxSteps, forKey: .maxSteps)
        try c.encode(aidClearWidthCm, forKey: .aidClearWidthCm)
        try c.encode(maxRampSlopePercent, forKey: .maxRampSlopePercent)
        try c.encode(handrailSides, forKey: .handrailSides)
        try c.encode(acceptedEntryDoorOperations, forKey: .acceptedEntryDoorOperations)
        try c.encode(turningDiameterCm, forKey: .turningDiameterCm)
    }

    public func isSet(_ key: ProfileParameterKey) -> Bool {
        switch key {
        case .maxSteps: maxSteps != nil
        case .aidClearWidthCm: aidClearWidthCm != nil
        case .maxRampSlopePercent: maxRampSlopePercent != nil
        // R02 falls back to "any" when unset, so it never blocks the requirement.
        case .handrailSides: true
        // R05: the engine treats an unset list per its own rules; it does not make R05 inactive in the editor.
        case .acceptedEntryDoorOperations: true
        case .turningDiameterCm: turningDiameterCm != nil
        }
    }

    /// Validation issues of the numeric parameters (editing rules, 04 §4 "invalid value inline").
    public var issues: [ProfileParameterKey: ParameterValidationError] {
        var result: [ProfileParameterKey: ParameterValidationError] = [:]
        if let maxSteps, let error = ProfileParameterKey.maxSteps.validate(Double(maxSteps)) { result[.maxSteps] = error }
        let numeric: [(ProfileParameterKey, Double?)] = [
            (.aidClearWidthCm, aidClearWidthCm), (.maxRampSlopePercent, maxRampSlopePercent), (.turningDiameterCm, turningDiameterCm),
        ]
        for (key, value) in numeric {
            if let value, let error = key.validate(value) { result[key] = error }
        }
        return result
    }

    public var isValid: Bool { issues.isEmpty }
}

/// Parameter keys of catalog v1 (08 §4), with their editing rules.
public enum ProfileParameterKey: String, CaseIterable, Sendable {
    case maxSteps, aidClearWidthCm, maxRampSlopePercent, handrailSides, acceptedEntryDoorOperations, turningDiameterCm

    /// Allowed range for numeric parameters (inclusive). `nil` for non-numeric ones.
    public var allowedRange: ClosedRange<Double>? {
        switch self {
        case .maxSteps: 0...20
        case .aidClearWidthCm: 30...200
        case .maxRampSlopePercent: 1...20
        case .turningDiameterCm: 50...300
        case .handrailSides, .acceptedEntryDoorOperations: nil
        }
    }

    /// Unit shown next to the field.
    public var unit: ParameterUnit? {
        switch self {
        case .maxSteps: .steps
        case .aidClearWidthCm, .turningDiameterCm: .centimetres
        case .maxRampSlopePercent: .percent
        case .handrailSides, .acceptedEntryDoorOperations: nil
        }
    }

    public var requiresInteger: Bool { self == .maxSteps }

    /// Requirements that cannot be evaluated while this parameter is unset (shown as "Needs your width").
    public var dependentRequirements: [RequirementID] {
        switch self {
        case .maxSteps: [.r01]
        case .aidClearWidthCm: [.r04, .r08, .r09]
        case .maxRampSlopePercent: [.r03]
        case .turningDiameterCm: [.r14]
        case .handrailSides: [.r02]
        case .acceptedEntryDoorOperations: [.r05]
        }
    }

    public func validate(_ value: Double) -> ParameterValidationError? {
        guard let range = allowedRange else { return nil }
        guard value.isFinite else { return .notANumber }
        if requiresInteger, value.rounded() != value { return .notWholeNumber }
        return range.contains(value) ? nil : .outOfRange(range)
    }

    /// Parses user input (either `.` or `,` as the decimal separator, as typed on Turkish keyboards) and validates it.
    /// An empty field means "not set" and is valid (`.success(nil)`).
    public func parse(_ text: String) -> Result<Double?, ParameterValidationError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .success(nil) }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), normalized.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }) else {
            return .failure(.notANumber)
        }
        if let error = validate(value) { return .failure(error) }
        return .success(value)
    }
}

public enum ParameterUnit: Sendable {
    case steps, centimetres, percent
}

public enum ParameterValidationError: Error, Hashable, Sendable {
    case notANumber
    case notWholeNumber
    case outOfRange(ClosedRange<Double>)
}

/// The profile exactly as sent to the API (08 §3): no name, no local id. Encodes to
/// `{ schemaVersion, catalogVersion, templateKey, parameters: {…}, settings: {"R01": "critical", …} }`.
public struct NeedsProfileBody: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = "1.0"

    public var schemaVersion: String
    public var catalogVersion: String
    /// Only used to show "Based on: … template"; never sent to analytics (08 §5).
    public var templateKey: String?
    public var parameters: ProfileParameters
    public var settings: [RequirementID: Importance]

    public init(
        schemaVersion: String = NeedsProfileBody.currentSchemaVersion,
        catalogVersion: String = RequirementCatalog.version,
        templateKey: String? = nil,
        parameters: ProfileParameters = ProfileParameters(),
        settings: [RequirementID: Importance] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.catalogVersion = catalogVersion
        self.templateKey = templateKey
        self.parameters = parameters
        self.settings = settings
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, catalogVersion, templateKey, parameters, settings
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(String.self, forKey: .schemaVersion)
        catalogVersion = try c.decode(String.self, forKey: .catalogVersion)
        templateKey = try c.decodeIfPresent(String.self, forKey: .templateKey)
        parameters = try c.decodeIfPresent(ProfileParameters.self, forKey: .parameters) ?? ProfileParameters()
        // Tolerate importance values from a newer app version: unknown values are dropped, not fatal.
        let raw = try c.decodeIfPresent([String: String].self, forKey: .settings) ?? [:]
        settings = raw.reduce(into: [:]) { result, entry in
            if let importance = Importance(rawValue: entry.value) { result[RequirementID(entry.key)] = importance }
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(catalogVersion, forKey: .catalogVersion)
        try c.encode(templateKey, forKey: .templateKey)
        try c.encode(parameters, forKey: .parameters)
        try c.encode(settings, forKey: .settings)
    }

    /// Importance of a requirement; requirements missing from `settings` count as `off`.
    public func importance(of id: RequirementID) -> Importance { settings[id] ?? .off }

    /// Requirements the user turned on but that still need a parameter (e.g. R04 without `aidClearWidthCm`).
    /// The editor shows them as "Needs your width"; the engine treats them as off (08 §3).
    public var inactiveRequirements: Set<RequirementID> {
        var result = Set<RequirementID>()
        for key in ProfileParameterKey.allCases where !parameters.isSet(key) {
            for id in key.dependentRequirements where importance(of: id) != .off { result.insert(id) }
        }
        return result
    }

    /// Up to `limit` requirements ordered by importance, then catalog order; `off` ones are left out.
    public func topRequirements(limit: Int = 3) -> [RequirementID] {
        let order = RequirementCatalog.v1.map(\.id)
        return order
            .filter { importance(of: $0) != .off }
            .enumerated()
            .sorted { lhs, rhs in
                let (l, r) = (importance(of: lhs.element).rank, importance(of: rhs.element).rank)
                return l != r ? l > r : lhs.offset < rhs.offset
            }
            .prefix(limit)
            .map(\.element)
    }

    /// The catalog template this profile started from, if any.
    public var template: ProfileTemplateKey? { templateKey.flatMap(ProfileTemplateKey.init(rawValue:)) }
}

/// A profile as kept on this phone. `id` and `name` are local only and are never part of the request body.
public struct StoredProfile: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var updatedAt: Date
    public var body: NeedsProfileBody

    public init(id: UUID = UUID(), name: String, createdAt: Date = .now, updatedAt: Date? = nil, body: NeedsProfileBody) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.body = body
    }
}
