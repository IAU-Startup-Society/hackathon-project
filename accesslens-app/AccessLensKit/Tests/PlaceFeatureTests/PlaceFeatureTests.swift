import Domain
import Foundation
import Testing
@testable import PlaceFeature

/// Assertions avoid English text where possible: the simulator may run in Turkish.
@Suite("Reason and fact copy")
struct ReasonCopyTests {
    let en = Locale(identifier: "en_US")
    let tr = Locale(identifier: "tr_TR")

    @Test("Every reason code has its own sentence for every requirement")
    func everyReason() {
        let fallback = SuitabilityText.generic(.unknown("NEW_CODE"), .r01)
        for reason in ReasonCode.allCases {
            for definition in RequirementCatalog.v1 {
                let text = SuitabilityText.sentence(requirement: definition.id, reason: reason, args: [:])
                #expect(!text.isEmpty)
                #expect(text != fallback, "\(definition.id.rawValue).\(reason.rawValue)")
            }
        }
        #expect(SuitabilityText.sentence(requirement: .r01, reason: .unknown("NEW_CODE"), args: [:]) == fallback)
    }

    @Test("Every requirement, tier and state has a label")
    func labels() {
        let unknown = SuitabilityText.requirement(RequirementID("R99"))
        for definition in RequirementCatalog.v1 { #expect(SuitabilityText.requirement(definition.id) != unknown) }
        #expect(Set((0...4).map { SuitabilityText.tier($0) }).count == 5)
        #expect(SuitabilityText.tier(2, venueDeclared: true) != SuitabilityText.tier(2))
        let states: [RequirementState] = [.satisfied, .notSatisfied, .unknown, .conflicting, .notApplicable]
        #expect(Set(states.map { SuitabilityText.state($0).glyph }).count == 5)
        #expect(Set(states.map { SuitabilityText.state($0).label }).count == 5)
    }

    @Test("Measured sentences use the args: value, uncertainty and the user's limit (08 §10)")
    func measured() {
        let args: [String: MessageArgument] = ["value": .number(78), "uncertainty": .number(1), "limit": .number(80), "checkpoint": .string("RR1")]
        let text = SuitabilityText.sentence(requirement: .r08, reason: .widthBelowMinimum, args: args, locale: en)
        #expect(text.contains(SuitabilityText.measuredSubject(.r08)!))
        #expect(text.contains("78 cm"))
        #expect(text.contains("±1"))
        #expect(text.contains("80 cm"))
        // Missing args fall back to the plain sentence instead of printing placeholders.
        #expect(SuitabilityText.sentence(requirement: .r08, reason: .widthBelowMinimum, args: [:]) == SuitabilityText.generic(.widthBelowMinimum, .r08))
        let steps = SuitabilityText.sentence(requirement: .r01, reason: .stepsExceedLimit, args: ["steps": .number(4), "maxSteps": .number(0)])
        #expect(steps.contains("4") && steps.contains("0"))
    }

    @Test("Numbers follow the locale: Turkish decimal comma and percent sign first")
    func numbers() {
        #expect(SuitabilityText.number(8.33, locale: en) == "8.3")
        #expect(SuitabilityText.number(8.33, locale: tr) == "8,3")
        #expect(SuitabilityText.percent(8.33, locale: en) == "8.33%")
        #expect(SuitabilityText.percent(8.33, locale: tr) == "%8,33")
        #expect(SuitabilityText.centimetres(78, locale: en) == "78 cm")
        let slope = SuitabilityText.sentence(requirement: .r03, reason: .rampTooSteep,
                                             args: ["value": .number(9.5), "uncertainty": .number(0.5), "limit": .number(8.33)], locale: tr)
        #expect(slope.contains("%9,5"))
        #expect(slope.contains("±0,5"))
    }

    @Test("Fact values: unit, uncertainty, booleans and door operations")
    func facts() {
        let width = PlaceFact(checkpointID: nil, key: "door.clear_width_cm", featureType: "door", value: .number(90), unit: .cm, uncertainty: 1)
        #expect(FactText.value(width, locale: en).contains("90 cm"))
        #expect(FactText.value(width, locale: en).contains("±1"))
        let yes = PlaceFact(checkpointID: nil, key: "elevator.present", featureType: "elevator", value: .bool(true))
        let no = PlaceFact(checkpointID: nil, key: "elevator.present", featureType: "elevator", value: .bool(false))
        #expect(FactText.value(yes) != FactText.value(no))
        #expect(FactText.doorOperation("automatic_sliding") != FactText.doorOperation("something_new"))
        #expect(FactText.label("steps.count") != FactText.label("unknown.key"))
    }

    @Test("Every catalog key has a Turkish translation")
    func turkishCatalog() throws {
        let bundle = SuitabilityText.bundle
        let trPath = try #require(bundle.path(forResource: "tr", ofType: "lproj"))
        func keys(_ path: String) -> Set<String> {
            var keys = Set<String>()
            for table in ["Localizable.strings", "Localizable.stringsdict"] {
                if let dict = NSDictionary(contentsOfFile: (path as NSString).appendingPathComponent(table)) as? [String: Any] {
                    keys.formUnion(dict.keys)
                }
            }
            return keys
        }
        let trKeys = keys(trPath)
        #expect(trKeys.count > 150)
        for key in ["Must-haves", "See all reasons", "Access details", "Visitor experiences", "%@ not measured yet.", "Use this entrance: %@"] {
            #expect(trKeys.contains(key), "missing tr: \(key)")
        }
    }
}

@MainActor
@Suite("Place detail model")
struct PlaceDetailModelTests {
    func makeModel(_ suitability: FakeSuitabilityService = FakeSuitabilityService()) -> PlaceDetailModel {
        PlaceDetailModel(placeID: FixtureData.fixturePlaceID, placesService: FakePlacesService(), suitabilityService: suitability)
    }

    @Test("Detail loads with facts and sources; reviews load")
    func detail() async {
        let model = makeModel()
        await model.loadDetail()
        guard case .loaded(let detail) = model.detail else { Issue.record("not loaded"); return }
        #expect(detail.facts?.isEmpty == false)
        #expect(detail.sources?.fromFixture == true)
        await model.loadReviews()
        #expect(model.reviews?.summary.count == 1)
    }

    @Test("Switching the profile re-evaluates and announces the new status")
    func profileSwitch() async {
        let suitability = FakeSuitabilityService()
        let model = makeModel(suitability)
        await model.evaluate(profile: nil)
        #expect(model.result == .noProfile)

        await model.evaluate(profile: ProfileTemplate.template(.manualWheelchair).makeBody())
        guard case .loaded(let first) = model.result else { Issue.record("not loaded"); return }
        #expect(first.status == .cannotConfirm)
        #expect(first.lead?.requirementID == .r03)
        #expect(first.inactiveRequirements.map(\.requirementID) == [.r04, .r08, .r09], "width is empty in the template")
        #expect(model.announcement == nil, "the first result is not announced")

        let start = ContinuousClock.now
        await model.evaluate(profile: ProfileTemplate.template(.walkerRollator).makeBody())
        #expect(ContinuousClock.now - start < .seconds(1))
        guard case .loaded(let second) = model.result else { Issue.record("not loaded"); return }
        #expect(second.status == .meetsMustHaves)
        #expect(model.announcement == .meetsMustHaves)
        #expect(await suitability.evaluatedProfiles.count == 2)
    }

    @Test("Evaluation failure is shown and Retry recovers")
    func failure() async {
        let suitability = FakeSuitabilityService(behavior: .fail(.offline))
        let model = makeModel(suitability)
        let profile = ProfileTemplate.template(.walkerRollator).makeBody()
        await model.evaluate(profile: profile)
        #expect(model.result == .failed(.offline))
        await suitability.setBehavior(.succeed)
        await model.retryEvaluation()
        guard case .loaded = model.result else { Issue.record("not loaded"); return }
    }
}
