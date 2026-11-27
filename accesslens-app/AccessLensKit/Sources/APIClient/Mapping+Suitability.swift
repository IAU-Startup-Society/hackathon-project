import Domain
import Foundation

/// Suitability, personalised query, facts and reviews: generated contract types → Domain (07 §4.3–4.5).
/// Reviews are bridged through JSON (the Domain coding keys follow the API JSON); shapes with anyOf values are
/// mapped field by field.
extension Mapping {
    static func bridge<T: Decodable>(_ value: some Encodable, as type: T.Type) throws -> T {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            return try APIJSON.makeDecoder().decode(T.self, from: encoder.encode(value))
        } catch {
            throw DomainError.decoding(String(describing: error))
        }
    }

    /// Needs profile body → generated request type. `NeedsProfileBody` encodes exactly the 08 §3 body.
    static func profile(_ body: NeedsProfileBody) throws -> Components.Schemas.NeedsProfile {
        do {
            return try JSONDecoder().decode(Components.Schemas.NeedsProfile.self, from: JSONEncoder().encode(body))
        } catch {
            throw DomainError.decoding("profile: \(error)")
        }
    }

    static func personalPlaceList(_ dto: Components.Schemas.QueryPlacesResponse) -> PlaceList {
        PlaceList(items: dto.items.map(personalPlaceSummary), truncated: dto.truncated)
    }

    static func personalPlaceSummary(_ dto: Components.Schemas.PersonalPlaceSummary) -> PlaceSummary {
        PlaceSummary(
            id: uuid(dto.id),
            name: dto.name,
            category: .make(rawValue: dto.category.rawValue),
            location: Coordinate(lat: dto.location.lat, lon: dto.location.lon),
            evidence: evidence(dto.evidence),
            hasTour: dto.hasTour,
            suitability: suitabilitySummary(dto.suitability),
            isFixture: dto.isFixture
        )
    }

    static func suitabilitySummary(_ dto: Components.Schemas.SuitabilitySummary) -> SuitabilitySummary {
        SuitabilitySummary(
            status: .make(rawValue: dto.status.rawValue),
            coverage: .init(known: dto.coverage.known, applicable: dto.coverage.applicable),
            lead: dto.lead.map {
                SuitabilityLead(
                    requirementID: RequirementID($0.requirementId.rawValue),
                    state: .make(rawValue: $0.state.rawValue),
                    reason: .make(rawValue: $0.reason.rawValue)
                )
            }
        )
    }

    static func evaluation(_ dto: Components.Schemas.EvaluateSuitabilityResponse) throws -> SuitabilityEvaluation {
        SuitabilityEvaluation(results: dto.results.map(suitabilityResult), notFound: dto.notFound.compactMap(UUID.init(uuidString:)))
    }

    // anyOf payloads (fact values, message args) are mapped by hand: re-encoding a generated anyOf value writes every
    // decoded alternative into one container, which Foundation's encoder rejects.

    static func suitabilityResult(_ dto: Components.Schemas.SuitabilityResult) -> SuitabilityResult {
        SuitabilityResult(
            placeID: uuid(dto.placeId),
            isFixture: dto.isFixture,
            status: .make(rawValue: dto.status.rawValue),
            engineVersion: dto.engineVersion,
            catalogVersion: dto.catalogVersion,
            asOf: dto.asOf,
            chosenEntrance: dto.chosenEntrance.map { .init(checkpointID: uuid($0.checkpointId), name: $0.name) },
            coverage: .init(known: dto.coverage.known, applicable: dto.coverage.applicable, weighted: dto.coverage.weighted),
            results: dto.results.map(requirementResult),
            otherEntrances: dto.otherEntrances.map {
                OtherEntrance(checkpointID: uuid($0.checkpointId), name: $0.name, failing: $0.failing.map { RequirementID($0.rawValue) })
            },
            inactiveRequirements: dto.inactiveRequirements.map {
                InactiveRequirement(
                    requirementID: RequirementID($0.requirementId.rawValue),
                    importance: Importance(rawValue: $0.importance.rawValue) ?? .preferred,
                    parameter: $0.parameter.rawValue
                )
            }
        )
    }

    static func requirementResult(_ dto: Components.Schemas.RequirementResult) -> RequirementResult {
        RequirementResult(
            requirementID: RequirementID(dto.requirementId.rawValue),
            importance: Importance(rawValue: dto.importance.rawValue) ?? .preferred,
            state: .make(rawValue: dto.state.rawValue),
            reason: .make(rawValue: dto.reason.rawValue),
            checkpointID: dto.checkpointId.flatMap(UUID.init(uuidString:)),
            facts: dto.facts.map {
                SuitabilityFact(key: $0.key, value: factValue($0.value?.value1, $0.value?.value2, $0.value?.value3), tier: $0.tier)
            },
            evidence: dto.evidence.map {
                SuitabilityEvidence(
                    observationID: uuid($0.observationId),
                    measurementID: $0.measurementId.flatMap(UUID.init(uuidString:)),
                    observedAt: $0.observedAt,
                    tier: $0.tier
                )
            },
            notes: dto.notes.map(\.rawValue),
            message: SuitabilityMessage(
                key: dto.message.key,
                args: dto.message.args.additionalProperties.compactMapValues { arg in
                    if let number = arg.value2 { return .number(number) }
                    return arg.value1.map(MessageArgument.string)
                }
            )
        )
    }

    /// anyOf string | number | boolean | null. A JSON number never decodes as String or Bool, so the order is safe.
    static func factValue(_ string: String?, _ number: Double?, _ bool: Bool?) -> FactValue {
        if let bool { return .bool(bool) }
        if let number { return .number(number) }
        if let string { return .string(string) }
        return .none
    }

    static func placeFacts(_ dto: [Components.Schemas.PlaceFact]?) -> [PlaceFact]? {
        dto.map { facts in
            facts.map {
                PlaceFact(
                    checkpointID: $0.checkpointId.flatMap(UUID.init(uuidString:)),
                    key: $0.key,
                    featureType: $0.featureType,
                    state: .make(rawValue: $0.state.rawValue),
                    value: factValue($0.value?.value1, $0.value?.value2, $0.value?.value3),
                    unit: $0.unit.flatMap { FactUnit(rawValue: $0.rawValue) },
                    uncertainty: $0.uncertainty,
                    tier: $0.tier,
                    lastObservedAt: $0.lastObservedAt,
                    observationIDs: $0.observationIds.compactMap(UUID.init(uuidString:)),
                    notes: $0.notes.map(\.rawValue)
                )
            }
        }
    }

    static func placeSources(_ dto: Components.Schemas.PlaceSources?) -> PlaceSources? {
        dto.map {
            PlaceSources(
                communityObservations: $0.communityObservations,
                venueDeclaredObservations: $0.venueDeclaredObservations,
                fromFixture: $0.fromFixture
            )
        }
    }

    static func reviewList(_ dto: Components.Schemas.ReviewList) -> ReviewList {
        let s = dto.summary
        return ReviewList(
            items: dto.items.compactMap { try? bridge($0, as: Review.self) },
            nextCursor: dto.nextCursor,
            summary: ReviewSummary(
                count: s.count,
                stepFreeYes: s.stepFreeEntry.yes, stepFreeNo: s.stepFreeEntry.no, stepFreePartly: s.stepFreeEntry.partly,
                restroomYes: s.restroomUsable.yes, restroomNo: s.restroomUsable.no,
                restSpotsYes: s.restSpots.yes, restSpotsNo: s.restSpots.no
            )
        )
    }

    static func bbox(_ area: BoundingBox) -> Components.Schemas.BboxObject {
        .init(minLon: area.minLon, minLat: area.minLat, maxLon: area.maxLon, maxLat: area.maxLat)
    }
}
