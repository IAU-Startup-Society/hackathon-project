import Domain
import Foundation

/// Explore copy built from codes (08 §9: the server sends codes, the app renders text).
enum ExploreText {
    /// "Ramp no steeper than my limit: not measured yet".
    static func lead(_ lead: SuitabilityLead) -> String {
        String(localized: "\(requirement(lead.requirementID)): \(reasonShort(lead.reason))", bundle: .module)
    }

    /// Pin / row VoiceOver label (04 §5.3): "Name. Status. 14 observations, updated today."
    static func accessibilityLabel(for place: PlaceSummary, status: String, now: Date = .now) -> String {
        var parts = [place.name, status]
        if let lead = place.suitability?.lead { parts.append(Self.lead(lead)) }
        parts.append(evidenceLine(place, now: now))
        if place.isFixture { parts.append(String(localized: "Demo fixture, not real data", bundle: .module)) }
        return parts.joined(separator: ". ")
    }

    /// "14 observations, updated 2 days ago" / "No observations yet".
    static func evidenceLine(_ place: PlaceSummary, now: Date = .now) -> String {
        let count = place.evidence?.publishedObservations ?? 0
        guard count > 0 else { return String(localized: "No observations yet", bundle: .module) }
        let observations = String(localized: "\(count) observations", bundle: .module)
        guard let date = place.evidence?.lastObservedAt else { return observations }
        let relative = date.formatted(.relative(presentation: .named))
        return String(localized: "\(observations), updated \(relative)", bundle: .module)
    }

    static func distance(meters: Double) -> String {
        let measurement = Measurement(value: meters, unit: UnitLength.meters)
        let text = measurement.formatted(.measurement(width: .abbreviated, usage: .road))
        return String(localized: "\(text) away", bundle: .module)
    }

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

    /// Short reason phrase for lists and the map preview.
    static func reasonShort(_ reason: ReasonCode) -> String {
        switch reason {
        case .stepFreeRoute: String(localized: "step-free way in", bundle: .module)
        case .stepsWithinLimit: String(localized: "within your limit", bundle: .module)
        case .handrailOK: String(localized: "as you need it", bundle: .module)
        case .measuredWithinLimit: String(localized: "meets your limit", bundle: .module)
        case .doorOperationAccepted: String(localized: "a door you can use", bundle: .module)
        case .elevatorInService: String(localized: "in service", bundle: .module)
        case .facilityConfirmed, .surfaceConfirmed: String(localized: "confirmed", bundle: .module)
        case .routeRecentlyChecked: String(localized: "checked recently", bundle: .module)
        case .stepsExceedLimit: String(localized: "more steps than your limit", bundle: .module)
        case .handrailMissing: String(localized: "no handrail", bundle: .module)
        case .handrailOneSideOnly: String(localized: "handrail on one side only", bundle: .module)
        case .rampTooSteep: String(localized: "steeper than your limit", bundle: .module)
        case .widthBelowMinimum: String(localized: "narrower than your width", bundle: .module)
        case .doorOperationNotAccepted: String(localized: "not a door you can use", bundle: .module)
        case .elevatorOutOfService: String(localized: "reported out of service", bundle: .module)
        case .elevatorAbsent: String(localized: "no elevator", bundle: .module)
        case .facilityConfirmedAbsent: String(localized: "confirmed absent", bundle: .module)
        case .obstructionReported: String(localized: "obstruction reported", bundle: .module)
        case .surfaceIssueReported: String(localized: "surface issue reported", bundle: .module)
        case .noEvidence: String(localized: "no information yet", bundle: .module)
        case .noMeasurement: String(localized: "not measured yet", bundle: .module)
        case .measurementBorderline: String(localized: "too close to your limit to tell", bundle: .module)
        case .methodNotAccepted: String(localized: "measurement method not accepted yet", bundle: .module)
        case .evidenceStale: String(localized: "information is old", bundle: .module)
        case .partialRouteCoverage: String(localized: "only part of the route has information", bundle: .module)
        case .noRouteData: String(localized: "no route information yet", bundle: .module)
        case .dependsOnUnknown: String(localized: "depends on missing information", bundle: .module)
        case .noRecentCheck: String(localized: "not checked recently", bundle: .module)
        case .parameterMissing: String(localized: "needs your setting", bundle: .module)
        case .conflictingEvidence: String(localized: "reports disagree", bundle: .module)
        case .conflictingMeasurements: String(localized: "measurements disagree", bundle: .module)
        case .noStepsOnRoute: String(localized: "no steps", bundle: .module)
        case .noRampOnRoute: String(localized: "no ramp on the way in", bundle: .module)
        case .singleLevel: String(localized: "single level", bundle: .module)
        case .noDoor: String(localized: "no door", bundle: .module)
        case .dependsOnAbsentFacility: String(localized: "not applicable", bundle: .module)
        case .noIndoorRoute: String(localized: "no indoor route", bundle: .module)
        case .unknown: String(localized: "details not available", bundle: .module)
        }
    }
}
