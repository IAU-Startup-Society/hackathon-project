import Foundation

// Measurements (P04-T10) and verifications (P03-T11) on an observation (07 §4.7, 06 §4.6). Wire strings follow
// `@accesslens/contracts` `facts.ts`. Every enum the server sends is open.

// MARK: - Measurements

/// What was measured (contracts `MEASUREMENT_QUANTITIES`).
public enum MeasurementQuantity: OpenEnum, CaseIterable {
    case clearWidth, slope, stepHeight, stepCount, thresholdHeight, turningDiameter, rampLength
    case unknown(String)

    public static let allCases: [MeasurementQuantity] = known.map(\.0)

    private static let known: [(MeasurementQuantity, String)] = [
        (.clearWidth, "clear_width"), (.slope, "slope"), (.stepHeight, "step_height"), (.stepCount, "step_count"),
        (.thresholdHeight, "threshold_height"), (.turningDiameter, "turning_diameter"), (.rampLength, "ramp_length"),
    ]

    public static func make(rawValue: String) -> MeasurementQuantity { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }

    /// Units allowed for this quantity, the first being the default (contracts `MEASUREMENT_UNITS_BY_QUANTITY`).
    public var units: [MeasurementUnit] {
        switch self {
        case .clearWidth, .stepHeight, .thresholdHeight, .turningDiameter, .rampLength: [.cm, .mm]
        case .slope: [.percent, .degrees]
        case .stepCount: [.count]
        case .unknown: []
        }
    }

    /// Quantities that can be measured on a feature type (contracts `MEASUREMENT_QUANTITIES_BY_FEATURE`).
    /// Empty: the feature type takes no measurement.
    public static func applicable(to type: FeatureType) -> [MeasurementQuantity] {
        switch type {
        case .entrance, .door: [.clearWidth, .thresholdHeight]
        case .threshold: [.thresholdHeight]
        case .accessibleRestroom: [.clearWidth, .turningDiameter]
        case .passage, .passageNarrowing: [.clearWidth]
        case .ramp: [.slope, .rampLength]
        case .curbRamp: [.slope]
        case .stairs, .step: [.stepHeight, .stepCount]
        default: []
        }
    }
}

/// Unit of a measurement (contracts `MEASUREMENT_UNITS`).
public enum MeasurementUnit: OpenEnum, CaseIterable {
    case cm, mm, percent, degrees, count
    case unknown(String)

    public static let allCases: [MeasurementUnit] = known.map(\.0)

    private static let known: [(MeasurementUnit, String)] = [
        (.cm, "cm"), (.mm, "mm"), (.percent, "percent"), (.degrees, "degrees"), (.count, "count"),
    ]

    public static func make(rawValue: String) -> MeasurementUnit { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// How it was measured (contracts `MEASUREMENT_METHODS`).
public enum MeasurementMethod: OpenEnum, CaseIterable {
    case tapeMeasure, laserMeasure, digitalLevel, inclinometerApp, arMeasureLidar, arMeasure, visualEstimate, venueDeclared
    case unknown(String)

    public static let allCases: [MeasurementMethod] = known.map(\.0)

    private static let known: [(MeasurementMethod, String)] = [
        (.tapeMeasure, "tape_measure"), (.laserMeasure, "laser_measure"), (.digitalLevel, "digital_level"),
        (.inclinometerApp, "inclinometer_app"), (.arMeasureLidar, "ar_measure_lidar"), (.arMeasure, "ar_measure"),
        (.visualEstimate, "visual_estimate"), (.venueDeclared, "venue_declared"),
    ]

    public static func make(rawValue: String) -> MeasurementMethod { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }

    /// Methods a contributor can pick when adding a measurement by hand (04 §5.6). AR measuring and
    /// venue-declared values come from other flows.
    public static let manualEntry: [MeasurementMethod] = [.tapeMeasure, .laserMeasure, .digitalLevel, .inclinometerApp, .visualEstimate]

    /// Counts for personal results (contracts `RESULT_ELIGIBLE_MEASUREMENT_METHODS`, 08 §6.1 rule 5). The server's
    /// `usedForResults` is authoritative; this is for the hint shown before saving.
    public var isUsedForResults: Bool {
        switch self {
        case .tapeMeasure, .laserMeasure, .digitalLevel, .inclinometerApp, .venueDeclared: true
        default: false
        }
    }
}

/// `POST /v1/observations/{id}/measurements`.
public struct NewMeasurement: Hashable, Sendable {
    public var quantity: MeasurementQuantity
    public var value: Double
    public var unit: MeasurementUnit
    public var method: MeasurementMethod
    /// ± in `unit`; nil = the method default (08 §6.4).
    public var uncertainty: Double?
    public var measuredAt: Date?
    /// e.g. "iPhone14,5". No device identifiers.
    public var deviceModel: String?
    public var note: String?

    public init(
        quantity: MeasurementQuantity, value: Double, unit: MeasurementUnit, method: MeasurementMethod,
        uncertainty: Double? = nil, measuredAt: Date? = nil, deviceModel: String? = nil, note: String? = nil
    ) {
        self.quantity = quantity
        self.value = value
        self.unit = unit
        self.method = method
        self.uncertainty = uncertainty
        self.measuredAt = measuredAt
        self.deviceModel = deviceModel
        self.note = note
    }

    /// Client-side check mirroring the server (quantity applies to the feature, unit to the quantity, step counts
    /// are whole numbers, value 0…100 000, ± 0…10 000).
    public func isValid(for type: FeatureType) -> Bool {
        MeasurementQuantity.applicable(to: type).contains(quantity)
            && quantity.units.contains(unit)
            && value.isFinite && (0...100_000).contains(value)
            && (quantity != .stepCount || value.rounded() == value)
            && (uncertainty.map { $0.isFinite && (0...10_000).contains($0) } ?? true)
    }
}

/// A stored measurement (`Measurement` in the contract; renamed to avoid Foundation's `Measurement`).
public struct RecordedMeasurement: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var observationID: UUID
    public var quantity: MeasurementQuantity
    public var value: Double
    public var unit: MeasurementUnit
    public var method: MeasurementMethod
    public var uncertainty: Double?
    public var measuredAt: Date
    /// False for visual estimates and AR measurements: kept, but not used for personal results.
    public var usedForResults: Bool

    public init(
        id: UUID, observationID: UUID, quantity: MeasurementQuantity, value: Double, unit: MeasurementUnit,
        method: MeasurementMethod, uncertainty: Double?, measuredAt: Date, usedForResults: Bool
    ) {
        self.id = id
        self.observationID = observationID
        self.quantity = quantity
        self.value = value
        self.unit = unit
        self.method = method
        self.uncertainty = uncertainty
        self.measuredAt = measuredAt
        self.usedForResults = usedForResults
    }
}

/// Locale-aware number entry for measurements: accepts the locale's decimal separator and, when it is the only
/// separator typed, the other one too ("8,5" and "8.5" are both 8.5 in Turkish and English).
public enum MeasurementNumber {
    public static func parse(_ text: String, locale: Locale = .current) -> Double? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !s.isEmpty else { return nil }
        let decimal = locale.decimalSeparator ?? "."
        let hasComma = s.contains(","), hasDot = s.contains(".")
        if hasComma && hasDot {
            // Both typed: the locale's decimal separator is the decimal, the other one groups thousands.
            let grouping = decimal == "," ? "." : ","
            s = s.replacingOccurrences(of: grouping, with: "")
            if decimal == "," { s = s.replacingOccurrences(of: ",", with: ".") }
        } else if hasComma {
            s = s.replacingOccurrences(of: ",", with: ".")
        }
        guard s.filter({ $0 == "." }).count <= 1,
              s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(s), value.isFinite else { return nil }
        return value
    }
}

// MARK: - Verifications

/// `confirm` = "still accurate"; `dispute` = "this is wrong"; `outdated` = "no longer true"; `resolved` =
/// obstruction gone (obstructions only).
public enum VerificationVerdict: OpenEnum, CaseIterable {
    case confirm, dispute, outdated, resolved
    case unknown(String)

    public static let allCases: [VerificationVerdict] = known.map(\.0)

    private static let known: [(VerificationVerdict, String)] = [
        (.confirm, "confirm"), (.dispute, "dispute"), (.outdated, "outdated"), (.resolved, "resolved"),
    ]

    public static func make(rawValue: String) -> VerificationVerdict { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// The observation's verification level after a verification (06 §4.6), as the API reports it.
public enum VerificationLevel: OpenEnum {
    case none, contributorConfirmed, communityCorroborated, professionallyVerified
    case unknown(String)

    private static let known: [(VerificationLevel, String)] = [
        (.none, "none"), (.contributorConfirmed, "contributor_confirmed"),
        (.communityCorroborated, "community_corroborated"), (.professionallyVerified, "professionally_verified"),
    ]

    public static func make(rawValue: String) -> VerificationLevel { known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue) }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `POST /v1/observations/{id}/verifications`.
public struct NewVerification: Hashable, Sendable {
    public var verdict: VerificationVerdict
    /// 1–1000 characters; blank is sent as nil.
    public var comment: String?
    public var evidenceMediaID: UUID?

    public init(verdict: VerificationVerdict, comment: String? = nil, evidenceMediaID: UUID? = nil) {
        self.verdict = verdict
        let trimmed = comment?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.comment = trimmed.flatMap { $0.isEmpty ? nil : String($0.prefix(1000)) }
        self.evidenceMediaID = evidenceMediaID
    }
}

/// `VerificationRecorded`.
public struct VerificationReceipt: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var observationID: UUID
    public var verdict: VerificationVerdict
    public var createdAt: Date
    public var verificationLevel: VerificationLevel

    public init(id: UUID, observationID: UUID, verdict: VerificationVerdict, createdAt: Date, verificationLevel: VerificationLevel) {
        self.id = id
        self.observationID = observationID
        self.verdict = verdict
        self.createdAt = createdAt
        self.verificationLevel = verificationLevel
    }
}

// MARK: - Service

/// Measurements and verifications on observations (07 §4.7).
///
/// Errors (`DomainError`): `.server(code: "forbidden")` — a guest on a published observation, or a contributor
/// verifying their own observation or scan; `.notFound` — someone else's draft, or a draft being verified;
/// `.server(code: "conflict")` — the same verdict twice; `.server(code: "validation_failed")` — quantity/unit not
/// valid for the feature, or `resolved` on a non-obstruction; `.server(code: "stale_state")` — rejected observation.
public protocol ObservationFactsService: Sendable {
    /// Fresh `GET /v1/me`: the role decides whether verification actions are offered.
    func currentUser() async throws -> CurrentUser
    func addMeasurement(observationID: UUID, _ measurement: NewMeasurement) async throws -> RecordedMeasurement
    func verify(observationID: UUID, _ verification: NewVerification) async throws -> VerificationReceipt
}

extension UserRole {
    /// Roles that may publish, verify and add connections (`PUBLISHER_ROLES` on the server).
    public var isContributor: Bool {
        switch self {
        case .contributor, .verifier, .moderator, .admin: true
        default: false
        }
    }
}
