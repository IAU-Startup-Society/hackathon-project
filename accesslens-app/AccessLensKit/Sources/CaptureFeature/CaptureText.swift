import Domain
import Foundation

/// Looks a string up in this module's `Localizable.xcstrings` (English keys, Turkish translations).
func C(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}

/// Plain-language text of the save-to-place flow (04 §5.7, §10). No compliance or "accessible" claims.
enum CaptureText {
    static func category(_ c: PlaceCategory) -> String {
        switch c {
        case .education: C("Education")
        case .government: C("Government")
        case .health: C("Health")
        case .culture: C("Culture")
        case .foodDrink: C("Food and drink")
        case .retail: C("Shop")
        case .transportHub: C("Transport")
        case .park: C("Park")
        case .sports: C("Sports")
        case .religious: C("Place of worship")
        case .office: C("Office")
        case .accommodation: C("Accommodation")
        case .other: C("Other")
        case .unknown: C("Other")
        }
    }

    static let categories: [PlaceCategory] = [
        .education, .government, .health, .culture, .foodDrink, .retail, .transportHub, .park, .sports, .religious,
        .office, .accommodation, .other,
    ]

    static func checkpointType(_ t: CheckpointType) -> String {
        switch t {
        case .entrance: C("Entrance")
        case .lobby: C("Lobby")
        case .corridor: C("Corridor")
        case .elevator: C("Elevator")
        case .stairs: C("Stairs")
        case .ramp: C("Ramp")
        case .restroom: C("Restroom")
        case .room: C("Room")
        case .seatingArea: C("Seating area")
        case .parking: C("Parking")
        case .outdoorPath: C("Outdoor path")
        case .other, .unknown: C("Other")
        }
    }

    static let checkpointTypes: [CheckpointType] = [
        .entrance, .lobby, .corridor, .elevator, .stairs, .ramp, .restroom, .room, .seatingArea, .parking, .outdoorPath, .other,
    ]

    static func feature(_ t: FeatureType) -> String {
        switch t {
        case .entrance: C("Entrance")
        case .stairs: C("Stairs")
        case .step: C("Step")
        case .threshold: C("Threshold")
        case .ramp: C("Ramp")
        case .curbRamp: C("Curb ramp")
        case .raisedCurb: C("Raised curb")
        case .door: C("Door")
        case .handrail: C("Handrail")
        case .elevator: C("Elevator")
        case .platformLift: C("Platform lift")
        case .escalator: C("Escalator")
        case .passage: C("Passage")
        case .passageNarrowing: C("Narrow passage")
        case .surface: C("Surface")
        case .obstruction: C("Obstruction")
        case .seating: C("Seating")
        case .accessibleRestroom: C("Accessible restroom sign")
        case .accessibleParking: C("Accessible parking sign")
        case .routeCheck: C("Route check")
        case .placeSurvey: C("Place survey")
        case .unknown: C("Other feature")
        }
    }

    static func via(_ v: StepFreeVia) -> String {
        switch v {
        case .level: C("Level")
        case .ramp: C("Ramp")
        case .platformLift: C("Platform lift")
        case .elevator: C("Elevator")
        }
    }

    /// Why an item was not published, in plain words (07 §4.7 skip codes).
    static func skipReason(_ code: PublishSkipCode) -> String {
        switch code {
        case .fixtureData: C("Recorded demo results can't be published to a real place.")
        case .notReviewed: C("Not confirmed yet — confirm it in Lens first.")
        case .rejected: C("You marked it as \"Not this\".")
        case .alreadyPublished: C("Already published.")
        case .noPlace: C("No place was chosen.")
        case .checkpointMismatch: C("The checkpoint doesn't belong to this place.")
        case .notFound: C("Not found — it may have expired.")
        case .unknown: C("Not published.")
        }
    }

    static func accuracy(_ metres: Double?) -> String {
        guard let metres else { return C("Accuracy unknown") }
        return C("Accurate to about \(Int(metres.rounded())) m")
    }

    static func distance(_ metres: Double) -> String {
        if metres < 1000 { return C("\(Int(metres.rounded())) m away") }
        let km = (metres / 1000).formatted(.number.precision(.fractionLength(1)))
        return C("\(km) km away")
    }

    static func message(_ error: any Error) -> String {
        switch error as? DomainError {
        case .offline, .unreachable, .notConnected: C("Can't reach AccessLens. Check your connection and try again.")
        case .rateLimited: C("Too many requests in a short time. Try again in a minute.")
        case .some(let e) where e.isForbidden: C("Only contributors can do this. Have an invite code?")
        case .server(let code, _, _) where code == "validation_failed": C("Some details aren't valid. Check them and try again.")
        case .server(let code, _, _) where code == "conflict": C("That conflicts with what's already there (for example, a second primary entrance).")
        default: C("That didn't work. Try again.")
        }
    }
}
