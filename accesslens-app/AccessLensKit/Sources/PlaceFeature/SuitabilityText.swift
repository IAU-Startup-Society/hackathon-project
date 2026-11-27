import Domain
import Foundation

/// Localized text for personal results (08 §9–10). The server sends `message.key` (`R08.WIDTH_BELOW_MINIMUM`) and
/// args; sentences are rendered here, numbers in the user's locale ("78 cm (±1)", Turkish "%8,3").
/// Copy rules (04 §10): never "accessible"/"compliant" as a verdict; unknown is said plainly ("not measured yet").
enum SuitabilityText {
    /// This module's resource bundle (string catalog); exposed for tests.
    static let bundle = Bundle.module

    // MARK: Sentences

    static func sentence(_ result: RequirementResult, locale: Locale = .current, now: Date = .now) -> String {
        sentence(requirement: result.requirementID, reason: result.reason, args: result.message.args, locale: locale, now: now)
    }

    static func sentence(
        requirement id: RequirementID, reason: ReasonCode, args: [String: MessageArgument],
        locale: Locale = .current, now: Date = .now
    ) -> String {
        let value = args["value"]?.number
        let limit = args["limit"]?.number
        let uncertainty = args["uncertainty"]?.number ?? 0
        let subject = measuredSubject(id)

        switch reason {
        case .measuredWithinLimit, .widthBelowMinimum, .rampTooSteep, .measurementBorderline:
            guard let subject, let value, let limit else { return generic(reason, id) }
            let v = quantity(value, for: id, locale: locale)
            let u = number(uncertainty, locale: locale)
            let l = quantity(limit, for: id, locale: locale)
            switch reason {
            case .measuredWithinLimit:
                return String(localized: "\(subject) \(v) (±\(u)) — meets your \(l).", bundle: .module, locale: locale)
            case .widthBelowMinimum where id == .r14:
                return String(localized: "\(subject) \(v) (±\(u)) — smaller than your \(l).", bundle: .module, locale: locale)
            case .widthBelowMinimum:
                return String(localized: "\(subject) \(v) (±\(u)) — narrower than your \(l).", bundle: .module, locale: locale)
            case .rampTooSteep:
                return String(localized: "\(subject) \(v) (±\(u)) — steeper than your \(l).", bundle: .module, locale: locale)
            default:
                return String(localized: "\(subject) \(v) (±\(u)) — too close to your \(l) to tell.", bundle: .module, locale: locale)
            }
        case .noMeasurement:
            guard let subject else { return generic(reason, id) }
            return String(localized: "\(subject) not measured yet.", bundle: .module, locale: locale)
        case .conflictingMeasurements:
            guard let subject else { return generic(reason, id) }
            return String(localized: "\(subject): measurements disagree.", bundle: .module, locale: locale)
        case .stepsWithinLimit:
            guard let steps = args["steps"]?.number, let max = args["maxSteps"]?.number else { return generic(reason, id) }
            return String(localized: "Steps: \(Int(steps)) — within your limit of \(Int(max)).", bundle: .module, locale: locale)
        case .stepsExceedLimit:
            guard let steps = args["steps"]?.number, let max = args["maxSteps"]?.number else {
                return String(localized: "No step-free way in.", bundle: .module, locale: locale)
            }
            return String(localized: "Steps: \(Int(steps)) — more than your limit of \(Int(max)).", bundle: .module, locale: locale)
        case .doorOperationAccepted, .doorOperationNotAccepted:
            guard let operation = args["operation"]?.string else { return generic(reason, id) }
            let door = FactText.doorOperation(operation, locale: locale)
            switch (reason, id) {
            case (.doorOperationAccepted, .r13):
                return String(localized: "Door: \(door).", bundle: .module, locale: locale)
            case (.doorOperationAccepted, _):
                return String(localized: "Door: \(door) — one you can use.", bundle: .module, locale: locale)
            case (_, .r13):
                return String(localized: "Door: \(door) — not automatic or powered.", bundle: .module, locale: locale)
            default:
                return String(localized: "Door: \(door) — not one you can use.", bundle: .module, locale: locale)
            }
        case .surfaceIssueReported:
            guard let condition = args["condition"]?.string else { return generic(reason, id) }
            return String(localized: "Surface reported as \(FactText.surfaceCondition(condition, locale: locale)).", bundle: .module, locale: locale)
        case .routeRecentlyChecked:
            guard let raw = args["checkedAt"]?.string, let date = try? Date(raw, strategy: .iso8601) else { return generic(reason, id) }
            let when = date.formatted(Date.RelativeFormatStyle(presentation: .named).locale(locale))
            return String(localized: "Main route checked clear \(when).", bundle: .module, locale: locale)
        default:
            return generic(reason, id, locale: locale)
        }
    }

    /// Sentence without arguments.
    static func generic(_ reason: ReasonCode, _ id: RequirementID, locale: Locale = .current) -> String {
        switch reason {
        case .stepFreeRoute: String(localized: "Step-free way in.", bundle: .module, locale: locale)
        case .stepsWithinLimit: String(localized: "Steps within your limit.", bundle: .module, locale: locale)
        case .handrailOK: String(localized: "Handrail on the steps as you need it.", bundle: .module, locale: locale)
        case .measuredWithinLimit: String(localized: "Measured within your limit.", bundle: .module, locale: locale)
        case .doorOperationAccepted: String(localized: "A door you can use.", bundle: .module, locale: locale)
        case .elevatorInService: String(localized: "Elevator in service (recently checked).", bundle: .module, locale: locale)
        case .facilityConfirmed where id == .r11: String(localized: "Seating confirmed.", bundle: .module, locale: locale)
        case .facilityConfirmed: String(localized: "Accessible restroom confirmed.", bundle: .module, locale: locale)
        case .routeRecentlyChecked: String(localized: "Main route checked clear recently.", bundle: .module, locale: locale)
        case .surfaceConfirmed: String(localized: "Firm, even surface confirmed.", bundle: .module, locale: locale)
        case .stepsExceedLimit: String(localized: "More steps than your limit.", bundle: .module, locale: locale)
        case .handrailMissing: String(localized: "No handrail on the steps.", bundle: .module, locale: locale)
        case .handrailOneSideOnly: String(localized: "Handrail on one side only.", bundle: .module, locale: locale)
        case .rampTooSteep: String(localized: "Ramp steeper than your limit.", bundle: .module, locale: locale)
        case .widthBelowMinimum: String(localized: "Narrower than your width.", bundle: .module, locale: locale)
        case .doorOperationNotAccepted: String(localized: "Not a door you can use.", bundle: .module, locale: locale)
        case .elevatorOutOfService: String(localized: "Elevator reported out of service.", bundle: .module, locale: locale)
        case .elevatorAbsent: String(localized: "No elevator to other floors.", bundle: .module, locale: locale)
        case .facilityConfirmedAbsent where id == .r11: String(localized: "Someone confirmed there is no seating.", bundle: .module, locale: locale)
        case .facilityConfirmedAbsent: String(localized: "Someone confirmed there is no accessible restroom.", bundle: .module, locale: locale)
        case .obstructionReported: String(localized: "An obstruction is reported on the main route.", bundle: .module, locale: locale)
        case .surfaceIssueReported: String(localized: "Surface problem reported.", bundle: .module, locale: locale)
        case .noEvidence: String(localized: "No information yet.", bundle: .module, locale: locale)
        case .noMeasurement: String(localized: "Not measured yet.", bundle: .module, locale: locale)
        case .measurementBorderline: String(localized: "Too close to your limit to tell.", bundle: .module, locale: locale)
        case .methodNotAccepted: String(localized: "Measured, but not with a method that counts yet.", bundle: .module, locale: locale)
        case .evidenceStale: String(localized: "Information is old — may have changed.", bundle: .module, locale: locale)
        case .partialRouteCoverage: String(localized: "Only part of the main route has information.", bundle: .module, locale: locale)
        case .noRouteData: String(localized: "No information about the main route yet.", bundle: .module, locale: locale)
        case .dependsOnUnknown: String(localized: "Depends on information we don't have yet.", bundle: .module, locale: locale)
        case .noRecentCheck where id == .r06: String(localized: "Elevator not checked recently.", bundle: .module, locale: locale)
        case .noRecentCheck: String(localized: "Nobody has checked the main route recently.", bundle: .module, locale: locale)
        case .parameterMissing: String(localized: "Needs your setting.", bundle: .module, locale: locale)
        case .conflictingEvidence: String(localized: "Reports disagree.", bundle: .module, locale: locale)
        case .conflictingMeasurements: String(localized: "Measurements disagree.", bundle: .module, locale: locale)
        case .noStepsOnRoute: String(localized: "No steps on the way in.", bundle: .module, locale: locale)
        case .noRampOnRoute: String(localized: "No ramp on the way in.", bundle: .module, locale: locale)
        case .singleLevel: String(localized: "One public level — no elevator needed.", bundle: .module, locale: locale)
        case .noDoor: String(localized: "Open entrance, no door.", bundle: .module, locale: locale)
        case .dependsOnAbsentFacility: String(localized: "Not applicable — there is no accessible restroom.", bundle: .module, locale: locale)
        case .noIndoorRoute: String(localized: "No indoor route.", bundle: .module, locale: locale)
        case .unknown: String(localized: "Details not available in this app version.", bundle: .module, locale: locale)
        }
    }

    /// Subject of measured requirements ("Restroom door", "Ramp slope").
    static func measuredSubject(_ id: RequirementID, locale: Locale = .current) -> String? {
        switch id {
        case .r03: String(localized: "Ramp slope", bundle: .module, locale: locale)
        case .r04: String(localized: "Entrance door", bundle: .module, locale: locale)
        case .r08: String(localized: "Restroom door", bundle: .module, locale: locale)
        case .r09: String(localized: "Passage", bundle: .module, locale: locale)
        case .r14: String(localized: "Restroom turning space", bundle: .module, locale: locale)
        default: nil
        }
    }

    // MARK: Labels

    static func requirement(_ id: RequirementID, locale: Locale = .current) -> String {
        switch id {
        case .r01: String(localized: "Steps I can manage at the entrance", bundle: .module, locale: locale)
        case .r02: String(localized: "Handrail on entrance steps", bundle: .module, locale: locale)
        case .r03: String(localized: "Ramp no steeper than my limit", bundle: .module, locale: locale)
        case .r04: String(localized: "Entrance door wide enough", bundle: .module, locale: locale)
        case .r05: String(localized: "Not a revolving-only entrance", bundle: .module, locale: locale)
        case .r06: String(localized: "Elevator to other floors", bundle: .module, locale: locale)
        case .r07: String(localized: "Accessible restroom", bundle: .module, locale: locale)
        case .r08: String(localized: "Accessible restroom door wide enough", bundle: .module, locale: locale)
        case .r09: String(localized: "Passages wide enough on the main route", bundle: .module, locale: locale)
        case .r10: String(localized: "No reported obstructions on the main route, recently checked", bundle: .module, locale: locale)
        case .r11: String(localized: "Seating to rest", bundle: .module, locale: locale)
        case .r12: String(localized: "Firm, even surfaces on the main route", bundle: .module, locale: locale)
        case .r13: String(localized: "Automatic or powered door", bundle: .module, locale: locale)
        case .r14: String(localized: "Turning space in the accessible restroom", bundle: .module, locale: locale)
        default: String(localized: "Requirement not available in this app version", bundle: .module, locale: locale)
        }
    }

    static func importanceGroup(_ importance: Importance) -> String {
        switch importance {
        case .critical: String(localized: "Must-haves", bundle: .module)
        case .important: String(localized: "Important", bundle: .module)
        case .preferred: String(localized: "Nice to have", bundle: .module)
        case .off: String(localized: "Not needed", bundle: .module)
        }
    }

    /// Glyph + word for a requirement state (✓ ✗ ? ≠ —); the word is for VoiceOver and colour-independence.
    static func state(_ state: RequirementState) -> (glyph: String, label: String) {
        switch state {
        case .satisfied: ("checkmark", String(localized: "Met", bundle: .module))
        case .notSatisfied: ("xmark", String(localized: "Not met", bundle: .module))
        case .unknown, .unknownValue: ("questionmark", String(localized: "Unknown", bundle: .module))
        case .conflicting: ("notequal", String(localized: "Reports disagree", bundle: .module))
        case .notApplicable: ("minus", String(localized: "Not applicable", bundle: .module))
        }
    }

    /// Evidence tier label (08 §6.2).
    static func tier(_ tier: Int, venueDeclared: Bool = false) -> String {
        if venueDeclared { return String(localized: "Declared by venue", bundle: .module) }
        switch tier {
        case 4: return String(localized: "Professionally verified", bundle: .module)
        case 3: return String(localized: "Corroborated by the community", bundle: .module)
        case 2: return String(localized: "Confirmed by a contributor", bundle: .module)
        case 1: return String(localized: "External information", bundle: .module)
        default: return String(localized: "Suggestion — not confirmed", bundle: .module)
        }
    }

    /// "Needs your width" for a missing profile parameter (08 §14 E1).
    static func needsParameter(_ parameter: String) -> String {
        switch parameter {
        case ProfileParameterKey.aidClearWidthCm.rawValue: String(localized: "Needs your width", bundle: .module)
        case ProfileParameterKey.maxSteps.rawValue: String(localized: "Needs your number of steps", bundle: .module)
        case ProfileParameterKey.maxRampSlopePercent.rawValue: String(localized: "Needs your slope limit", bundle: .module)
        case ProfileParameterKey.turningDiameterCm.rawValue: String(localized: "Needs your turning space", bundle: .module)
        default: String(localized: "Needs a setting in your profile", bundle: .module)
        }
    }

    // MARK: Numbers

    /// Locale-aware number with up to one decimal ("8,3" in Turkish).
    static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
    }

    /// "78 cm" or "8.3%" / "%8,3" depending on the requirement's unit.
    static func quantity(_ value: Double, for id: RequirementID, locale: Locale = .current) -> String {
        id == .r03 ? percent(value, locale: locale) : centimetres(value, locale: locale)
    }

    static func percent(_ value: Double, locale: Locale = .current) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(locale))
    }

    static func centimetres(_ value: Double, locale: Locale = .current) -> String {
        Measurement(value: value, unit: UnitLength.centimeters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))).locale(locale))
    }
}
