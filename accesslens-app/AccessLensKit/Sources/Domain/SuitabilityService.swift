import Foundation

/// Personalised reads (07 §4.4–4.5): suitability, personalised map query, search and reviews.
/// The profile body is sent per request and never stored by the server (ADR-014).
public protocol SuitabilityService: Sendable {
    /// `POST /v1/suitability/evaluate` (≤ 50 places).
    func evaluate(placeIDs: [UUID], profile: NeedsProfileBody, asOf: Date?) async throws -> SuitabilityEvaluation
    /// `POST /v1/places/query`: places in the area with a personal status summary.
    func query(area: BoundingBox, profile: NeedsProfileBody, categories: [PlaceCategory]?) async throws -> PlaceList
    /// `GET /v1/places/search`.
    func search(_ text: String, near: Coordinate?) async throws -> PlaceList
    /// `GET /v1/places/{id}/reviews`.
    func reviews(placeID: UUID) async throws -> ReviewList
}

/// Labelled fixture stand-in for previews, UI tests and builds without an API URL. It is **not** the engine:
/// every requirement has one canned outcome for the fixture place (`FixtureSuitability.outcomes`), the profile only
/// chooses which of them are listed, and the overall status follows the 08 §7.4 precedence over those canned lines.
/// Results carry `isFixture = true`; real places get no result.
public actor FakeSuitabilityService: SuitabilityService {
    public enum Behavior: Sendable {
        case succeed
        case fail(DomainError)
    }

    private var behavior: Behavior
    private let delay: Duration
    public private(set) var queriedProfiles: [NeedsProfileBody] = []
    public private(set) var evaluatedProfiles: [NeedsProfileBody] = []

    public init(behavior: Behavior = .succeed, delay: Duration = .zero) {
        self.behavior = behavior
        self.delay = delay
    }

    public func setBehavior(_ behavior: Behavior) { self.behavior = behavior }

    private func gate() async throws {
        if delay > .zero { try await Task.sleep(for: delay) }
        if case .fail(let error) = behavior { throw error }
    }

    public func evaluate(placeIDs: [UUID], profile: NeedsProfileBody, asOf: Date?) async throws -> SuitabilityEvaluation {
        evaluatedProfiles.append(profile)
        try await gate()
        let known = placeIDs.filter { $0 == FixtureData.fixturePlaceID }
        return SuitabilityEvaluation(
            results: known.map { FixtureSuitability.result(placeID: $0, profile: profile, asOf: asOf ?? FixtureSuitability.asOf) },
            notFound: placeIDs.filter { $0 != FixtureData.fixturePlaceID }
        )
    }

    public func query(area: BoundingBox, profile: NeedsProfileBody, categories: [PlaceCategory]?) async throws -> PlaceList {
        queriedProfiles.append(profile)
        try await gate()
        let items = FixtureData.placeList.items.map { place -> PlaceSummary in
            var place = place
            let result = FixtureSuitability.result(placeID: place.id, profile: profile, asOf: FixtureSuitability.asOf)
            place.suitability = SuitabilitySummary(
                status: result.status,
                coverage: .init(known: result.coverage.known, applicable: result.coverage.applicable),
                lead: result.lead.map { SuitabilityLead(requirementID: $0.requirementID, state: $0.state, reason: $0.reason) }
            )
            return place
        }
        return PlaceList(items: items, truncated: false)
    }

    public func search(_ text: String, near: Coordinate?) async throws -> PlaceList {
        try await gate()
        let needle = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return PlaceList(items: FixtureData.placeList.items.filter { $0.name.localizedCaseInsensitiveContains(needle) })
    }

    public func reviews(placeID: UUID) async throws -> ReviewList {
        try await gate()
        return placeID == FixtureData.fixturePlaceID ? FixtureSuitability.reviews : .empty
    }
}

/// Canned, clearly labelled fixture data for `FakeSuitabilityService` and the fixture place detail.
public enum FixtureSuitability {
    public static let asOf = Date(timeIntervalSince1970: 1_795_780_800) // 2026-11-27T12:00:00Z
    static let entranceID = UUID(uuidString: "00000000-0000-7000-8000-0000000000c1")!
    static let entranceName = "Main entrance"
    static let observationID = UUID(uuidString: "00000000-0000-7000-8000-0000000000b1")!

    /// One canned outcome per requirement for the fixture place.
    static let outcomes: [RequirementID: (RequirementState, ReasonCode, [String: MessageArgument])] = [
        .r01: (.satisfied, .stepFreeRoute, ["checkpoint": .string(entranceName)]),
        .r02: (.notApplicable, .noStepsOnRoute, ["checkpoint": .string(entranceName)]),
        .r03: (.unknown, .noMeasurement, ["checkpoint": .string(entranceName)]),
        .r04: (.satisfied, .measuredWithinLimit, ["checkpoint": .string(entranceName), "value": .number(90), "uncertainty": .number(1)]),
        .r05: (.satisfied, .doorOperationAccepted, ["checkpoint": .string(entranceName), "operation": .string("automatic_sliding")]),
        .r06: (.notApplicable, .singleLevel, [:]),
        .r07: (.unknown, .noEvidence, [:]),
        .r08: (.unknown, .dependsOnUnknown, [:]),
        .r09: (.unknown, .noRouteData, [:]),
        .r10: (.unknown, .noRecentCheck, [:]),
        .r11: (.satisfied, .facilityConfirmed, ["checkpoint": .string(entranceName)]),
        .r12: (.unknown, .noRouteData, [:]),
        .r13: (.satisfied, .doorOperationAccepted, ["checkpoint": .string(entranceName), "operation": .string("automatic_sliding")]),
        .r14: (.unknown, .dependsOnUnknown, [:]),
    ]

    /// Fixture result for `profile`; real (non-fixture) places get `NO_DATA`.
    public static func result(placeID: UUID, profile: NeedsProfileBody, asOf: Date) -> SuitabilityResult {
        let inactive = profile.inactiveRequirements
        var results: [RequirementResult] = []
        var inactiveList: [InactiveRequirement] = []
        for definition in RequirementCatalog.v1 {
            let importance = profile.importance(of: definition.id)
            guard importance != .off else { continue }
            if inactive.contains(definition.id) {
                let parameter = definition.parameters.first { !profile.parameters.isSet($0) }
                inactiveList.append(InactiveRequirement(requirementID: definition.id, importance: importance, parameter: parameter?.rawValue ?? ""))
                continue
            }
            guard let outcome = outcomes[definition.id] else { continue }
            let (state, reason, baseArgs) = outcome
            var args = baseArgs
            switch definition.id {
            case .r01: args["maxSteps"] = .number(Double(profile.parameters.maxSteps ?? 0))
            case .r03: args["limit"] = profile.parameters.maxRampSlopePercent.map(MessageArgument.number)
            case .r04: args["limit"] = profile.parameters.aidClearWidthCm.map(MessageArgument.number)
            default: break
            }
            let hasEvidence = state == .satisfied || state == .notApplicable
            results.append(RequirementResult(
                requirementID: definition.id, importance: importance, state: state, reason: reason,
                checkpointID: args["checkpoint"] == nil ? nil : entranceID,
                evidence: hasEvidence ? [SuitabilityEvidence(observationID: observationID, observedAt: asOf.addingTimeInterval(-7 * 86_400), tier: 2)] : [],
                message: SuitabilityMessage(key: "\(definition.id.rawValue).\(reason.rawValue)", args: args)
            ))
        }
        // R04 can fail for a wide aid: the canned door is 90 ± 1 cm.
        if let index = results.firstIndex(where: { $0.requirementID == .r04 }), let width = profile.parameters.aidClearWidthCm, width > 89 {
            results[index].state = .notSatisfied
            results[index].reason = .widthBelowMinimum
            results[index].message.key = "R04.WIDTH_BELOW_MINIMUM"
        }
        results.sort { lhs, rhs in
            (lhs.importance.rank, stateOrder(lhs.state)) > (rhs.importance.rank, stateOrder(rhs.state))
        }
        let isFixturePlace = placeID == FixtureData.fixturePlaceID
        let known = results.filter { $0.state != .unknown && $0.state != .conflicting && $0.state != .notApplicable }.count
        let applicable = results.filter { $0.state != .notApplicable }.count
        return SuitabilityResult(
            placeID: placeID, isFixture: isFixturePlace,
            status: isFixturePlace ? status(results) : .noData,
            engineVersion: "fixture", catalogVersion: RequirementCatalog.version, asOf: asOf,
            chosenEntrance: isFixturePlace ? .init(checkpointID: entranceID, name: entranceName) : nil,
            coverage: .init(known: isFixturePlace ? known : 0, applicable: applicable),
            results: isFixturePlace ? results : [],
            inactiveRequirements: inactiveList
        )
    }

    /// Sort key: not satisfied first, then conflicting, unknown, satisfied, not applicable (08 §14 E14).
    private static func stateOrder(_ state: RequirementState) -> Int {
        switch state {
        case .notSatisfied: 4
        case .conflicting: 3
        case .unknown, .unknownValue: 2
        case .satisfied: 1
        case .notApplicable: 0
        }
    }

    /// 08 §7.4 precedence over the canned lines.
    private static func status(_ results: [RequirementResult]) -> SuitabilityStatus {
        let critical = results.filter { $0.importance == .critical }
        if critical.isEmpty { return .noMustHavesSet }
        let applicable = critical.filter { $0.state != .notApplicable }
        if applicable.contains(where: { $0.state == .notSatisfied }) { return .barrier }
        if applicable.contains(where: { $0.state == .unknown || $0.state == .conflicting }) { return .cannotConfirm }
        if results.contains(where: { $0.importance == .important && $0.state == .notSatisfied }) { return .meetsMustHavesWithGaps }
        return .meetsMustHaves
    }

    /// General facts of the fixture place (labelled fixture).
    public static let facts: [PlaceFact] = [
        PlaceFact(checkpointID: entranceID, key: "step_free_route", featureType: "entrance", value: .string("yes"), tier: 2,
                  lastObservedAt: asOf.addingTimeInterval(-7 * 86_400), observationIDs: [observationID]),
        PlaceFact(checkpointID: entranceID, key: "step_free_via", featureType: "entrance", value: .string("ramp"), tier: 2,
                  lastObservedAt: asOf.addingTimeInterval(-7 * 86_400), observationIDs: [observationID]),
        PlaceFact(checkpointID: entranceID, key: "door.operation", featureType: "door", value: .string("automatic_sliding"), tier: 2,
                  lastObservedAt: asOf.addingTimeInterval(-7 * 86_400), observationIDs: [observationID]),
        PlaceFact(checkpointID: entranceID, key: "door.clear_width_cm", featureType: "door", value: .number(90), unit: .cm,
                  uncertainty: 1, tier: 2, lastObservedAt: asOf.addingTimeInterval(-7 * 86_400), observationIDs: [observationID]),
        PlaceFact(checkpointID: nil, key: "place.level_count", featureType: "place", value: .number(1), unit: .count, tier: 2,
                  lastObservedAt: asOf.addingTimeInterval(-400 * 86_400), observationIDs: [observationID]),
    ]

    public static let sources = PlaceSources(communityObservations: 3, venueDeclaredObservations: 0, fromFixture: true)

    public static let reviews = ReviewList(
        items: [
            Review(id: UUID(uuidString: "00000000-0000-7000-8000-0000000000e1")!, placeID: FixtureData.fixturePlaceID,
                   authorHandle: "Demo fixture", answers: .init(stepFreeEntry: "yes", restroomUsable: "not_checked", restSpots: "yes"),
                   body: "Demo fixture review — not a real visit.", language: "en", updatedAt: asOf.addingTimeInterval(-3 * 86_400)),
        ],
        summary: ReviewSummary(count: 1, stepFreeYes: 1, restSpotsYes: 1)
    )
}
