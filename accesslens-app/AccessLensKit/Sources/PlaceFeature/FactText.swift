import Domain
import Foundation

/// Labels and values for general facts ("What's here", 04 §5.4). Not personalised.
enum FactText {
    static func label(_ key: String) -> String {
        switch key {
        case "steps.count": String(localized: "Steps", bundle: .module)
        case "step_free_route": String(localized: "Step-free way in", bundle: .module)
        case "step_free_via": String(localized: "Step-free via", bundle: .module)
        case "door.operation": String(localized: "Door", bundle: .module)
        case "door.clear_width_cm": String(localized: "Door clear width", bundle: .module)
        case "handrail.sides": String(localized: "Handrail", bundle: .module)
        case "ramp.present": String(localized: "Ramp", bundle: .module)
        case "ramp.slope_percent": String(localized: "Ramp slope", bundle: .module)
        case "elevator.present": String(localized: "Elevator", bundle: .module)
        case "elevator.status": String(localized: "Elevator status", bundle: .module)
        case "passage.clear_width_cm": String(localized: "Passage clear width", bundle: .module)
        case "surface.condition": String(localized: "Surface", bundle: .module)
        case "restroom.accessible_designated": String(localized: "Designated accessible restroom", bundle: .module)
        case "restroom.turning_diameter_cm": String(localized: "Turning space", bundle: .module)
        case "seating.present": String(localized: "Seating", bundle: .module)
        case "obstruction.active": String(localized: "Obstruction", bundle: .module)
        case "route.clear_confirmed_at": String(localized: "Route checked clear", bundle: .module)
        case "place.level_count": String(localized: "Public levels", bundle: .module)
        case "place.accessible_restroom_absent": String(localized: "No accessible restroom (confirmed)", bundle: .module)
        case "place.seating_absent": String(localized: "No seating (confirmed)", bundle: .module)
        case "place.elevator_absent": String(localized: "No elevator (confirmed)", bundle: .module)
        default: String(localized: "Other information", bundle: .module)
        }
    }

    /// Value with unit and uncertainty: "90 cm (±1)", "Yes", "Automatic sliding door".
    static func value(_ fact: PlaceFact, locale: Locale = .current) -> String {
        switch fact.value {
        case .none:
            return String(localized: "Not known", bundle: .module)
        case .bool(let b):
            return b ? String(localized: "Yes", bundle: .module) : String(localized: "No", bundle: .module)
        case .number(let n):
            let text: String = switch fact.unit {
            case .cm: SuitabilityText.centimetres(n, locale: locale)
            case .percent: SuitabilityText.percent(n, locale: locale)
            case .count, nil: SuitabilityText.number(n, locale: locale)
            }
            guard let u = fact.uncertainty, u > 0 else { return text }
            return String(localized: "\(text) (±\(SuitabilityText.number(u, locale: locale)))", bundle: .module)
        case .string(let s):
            return stringValue(key: fact.key, s, locale: locale)
        }
    }

    static func stringValue(key: String, _ raw: String, locale: Locale = .current) -> String {
        switch key {
        case "door.operation": return doorOperation(raw, locale: locale)
        case "surface.condition": return surfaceCondition(raw, locale: locale).capitalizedFirst(locale: locale)
        case "route.clear_confirmed_at":
            guard let date = try? Date(raw, strategy: .iso8601) else { return raw }
            return date.formatted(Date.RelativeFormatStyle(presentation: .named).locale(locale))
        default: break
        }
        switch raw {
        case "yes": return String(localized: "Yes", bundle: .module)
        case "no": return String(localized: "No", bundle: .module)
        case "level": return String(localized: "Level access", bundle: .module)
        case "ramp": return String(localized: "Ramp", bundle: .module)
        case "platform_lift": return String(localized: "Platform lift", bundle: .module)
        case "elevator": return String(localized: "Elevator", bundle: .module)
        case "operational": return String(localized: "In service", bundle: .module)
        case "out_of_service": return String(localized: "Out of service", bundle: .module)
        case "left": return String(localized: "Left side", bundle: .module)
        case "right": return String(localized: "Right side", bundle: .module)
        case "both": return String(localized: "Both sides", bundle: .module)
        case "none": return String(localized: "None", bundle: .module)
        case "at_least_one": return String(localized: "At least one side", bundle: .module)
        default: return raw.replacingOccurrences(of: "_", with: " ")
        }
    }

    static func doorOperation(_ raw: String, locale: Locale = .current) -> String {
        switch raw {
        case "automatic_sliding": String(localized: "Automatic sliding door", bundle: .module, locale: locale)
        case "automatic_swing": String(localized: "Automatic swing door", bundle: .module, locale: locale)
        case "powered_button": String(localized: "Door with an opening button", bundle: .module, locale: locale)
        case "manual_swing": String(localized: "Manual swing door", bundle: .module, locale: locale)
        case "manual_sliding": String(localized: "Manual sliding door", bundle: .module, locale: locale)
        case "revolving": String(localized: "Revolving door", bundle: .module, locale: locale)
        case "no_door": String(localized: "No door (open entrance)", bundle: .module, locale: locale)
        default: String(localized: "Other door type", bundle: .module, locale: locale)
        }
    }

    /// Lower-case condition word for use inside sentences ("uneven").
    static func surfaceCondition(_ raw: String, locale: Locale = .current) -> String {
        switch raw {
        case "firm_even": String(localized: "firm and even", bundle: .module, locale: locale)
        case "uneven": String(localized: "uneven", bundle: .module, locale: locale)
        case "loose": String(localized: "loose", bundle: .module, locale: locale)
        case "damaged": String(localized: "damaged", bundle: .module, locale: locale)
        case "wet": String(localized: "wet", bundle: .module, locale: locale)
        default: String(localized: "unclear", bundle: .module, locale: locale)
        }
    }
}

extension String {
    /// Locale-aware capitalisation of the first letter (Turkish dotted İ, 04 §9).
    func capitalizedFirst(locale: Locale) -> String {
        guard let first else { return self }
        return String(first).uppercased(with: locale) + dropFirst()
    }
}
