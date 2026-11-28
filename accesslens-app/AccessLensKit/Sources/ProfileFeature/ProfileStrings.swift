import Domain
import Foundation

/// Localized labels for catalog data (08 §2, §4, §5). Keys are the English text; Turkish is in Localizable.xcstrings.
enum ProfileStrings {
    static func requirement(_ id: RequirementID) -> String {
        switch id {
        case .r01: String(localized: "Steps I can manage at the entrance", bundle: .module)
        case .r02: String(localized: "Handrail on entrance steps", bundle: .module)
        case .r03: String(localized: "Ramp no steeper than my limit", bundle: .module)
        case .r04: String(localized: "Entrance door wide enough", bundle: .module)
        case .r05: String(localized: "Not a revolving-only entrance", bundle: .module)
        case .r06: String(localized: "Elevator to other floors", bundle: .module)
        case .r07: String(localized: "Accessible restroom", bundle: .module)
        case .r08: String(localized: "Accessible restroom door wide enough", bundle: .module)
        case .r09: String(localized: "Passages wide enough on the main route", bundle: .module)
        case .r10: String(localized: "No reported obstructions on the main route, recently checked", bundle: .module)
        case .r11: String(localized: "Seating to rest", bundle: .module)
        case .r12: String(localized: "Firm, even surfaces on the main route", bundle: .module)
        case .r13: String(localized: "Automatic or powered door", bundle: .module)
        case .r14: String(localized: "Turning space in the accessible restroom", bundle: .module)
        default: String(localized: "Requirement not available in this app version", bundle: .module)
        }
    }

    static func importance(_ importance: Importance) -> String {
        switch importance {
        case .critical: String(localized: "Must-have", bundle: .module)
        case .important: String(localized: "Important", bundle: .module)
        case .preferred: String(localized: "Nice to have", bundle: .module)
        case .off: String(localized: "Not needed", bundle: .module)
        }
    }

    static func template(_ key: ProfileTemplateKey) -> String {
        switch key {
        case .manualWheelchair: String(localized: "Manual wheelchair", bundle: .module)
        case .poweredWheelchair: String(localized: "Powered wheelchair", bundle: .module)
        case .walkerRollator: String(localized: "Walker or rollator", bundle: .module)
        case .cane: String(localized: "Cane", bundle: .module)
        case .crutches: String(localized: "Crutches", bundle: .module)
        case .limitedStaminaBalance: String(localized: "Limited stamina or balance", bundle: .module)
        case .stroller: String(localized: "Stroller", bundle: .module)
        case .custom: String(localized: "Custom", bundle: .module)
        }
    }

    /// Decorative symbol for a starting point (the template name is always written next to it).
    static func templateSymbol(_ key: ProfileTemplateKey) -> String {
        switch key {
        case .manualWheelchair: "figure.roll"
        case .poweredWheelchair: "figure.roll.runningpace"
        case .walkerRollator: "figure.walk.motion"
        case .cane: "figure.walk"
        case .crutches: "figure.walk.diamond"
        case .limitedStaminaBalance: "chair.lounge"
        case .stroller: "stroller"
        case .custom: "slider.horizontal.3"
        }
    }

    /// Plural group heading for the review step: "Must-haves", "Important", "Nice to have".
    static func importanceGroup(_ importance: Importance) -> String {
        switch importance {
        case .critical: String(localized: "Must-haves", bundle: .module)
        case .important: String(localized: "Important", bundle: .module)
        case .preferred: String(localized: "Nice to have", bundle: .module)
        case .off: String(localized: "Not needed", bundle: .module)
        }
    }

    static func group(_ group: RequirementGroup) -> String {
        switch group {
        case .gettingIn: String(localized: "Getting in", bundle: .module)
        case .movingInside: String(localized: "Moving inside", bundle: .module)
        case .facilities: String(localized: "Facilities", bundle: .module)
        }
    }

    static func doorOperation(_ operation: AcceptedDoorOperation) -> String {
        switch operation {
        case .automaticSliding: String(localized: "Automatic sliding door", bundle: .module)
        case .automaticSwing: String(localized: "Automatic swing door", bundle: .module)
        case .poweredButton: String(localized: "Door with an opening button", bundle: .module)
        case .manualSwing: String(localized: "Manual swing door", bundle: .module)
        case .manualSliding: String(localized: "Manual sliding door", bundle: .module)
        case .revolving: String(localized: "Revolving door", bundle: .module)
        case .noDoor: String(localized: "No door (open entrance)", bundle: .module)
        }
    }

    static func handrail(_ sides: HandrailSidesRequirement) -> String {
        switch sides {
        case .any: String(localized: "On at least one side", bundle: .module)
        case .both: String(localized: "On both sides", bundle: .module)
        }
    }

    /// Plain-language prompt for an unset parameter (08 §3).
    static func needsParameter(_ key: ProfileParameterKey) -> String {
        switch key {
        case .maxSteps: String(localized: "Needs your number of steps", bundle: .module)
        case .aidClearWidthCm: String(localized: "Needs your width", bundle: .module)
        case .maxRampSlopePercent: String(localized: "Needs your slope limit", bundle: .module)
        case .turningDiameterCm: String(localized: "Needs your turning space", bundle: .module)
        case .handrailSides, .acceptedEntryDoorOperations: String(localized: "Needs a setting", bundle: .module)
        }
    }

    static func validation(_ error: ParameterValidationError, for key: ProfileParameterKey) -> String {
        switch error {
        case .notANumber:
            return String(localized: "Enter a number.", bundle: .module)
        case .notWholeNumber:
            return String(localized: "Enter a whole number.", bundle: .module)
        case .outOfRange(let range):
            let low = number(range.lowerBound), high = number(range.upperBound)
            switch key {
            case .maxSteps: return String(localized: "Enter a number of steps from \(low) to \(high).", bundle: .module)
            case .aidClearWidthCm: return String(localized: "Enter a width from \(low) to \(high) cm.", bundle: .module)
            case .maxRampSlopePercent: return String(localized: "Enter a slope from \(low) to \(high) percent.", bundle: .module)
            case .turningDiameterCm: return String(localized: "Enter a diameter from \(low) to \(high) cm.", bundle: .module)
            case .handrailSides, .acceptedEntryDoorOperations: return String(localized: "Enter a number.", bundle: .module)
            }
        }
    }

    // String(localized:) without interpolation, so the literal "%" is not read as a format specifier.
    static var adaSlopeReference: String {
        String(localized: "US 2010 ADA Standards: maximum running slope 1:12 (8.33 %).", bundle: .module)
    }

    static var turkeySlopeReference: String {
        String(localized: "Türkiye, zoning regulation (Planlı Alanlar İmar Yönetmeliği): the maximum depends on the ramp's rise — 1:12 up to 15 cm, 1:14 up to 50 cm, 1:16 up to 1 m, and 1:20 above 1 m.", bundle: .module)
    }

    /// Locale-aware number with up to two decimals and no grouping ("8,33" in Turkish).
    static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))
    }
}
