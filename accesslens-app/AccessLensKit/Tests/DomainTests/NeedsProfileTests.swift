import Foundation
import Testing
@testable import Domain

/// The request body from 08 §3, verbatim.
private let spec083JSON = #"""
{
  "schemaVersion": "1.0",
  "catalogVersion": "2026.11-1",
  "templateKey": "manual_wheelchair",
  "parameters": {
    "maxSteps": 0,
    "aidClearWidthCm": 80,
    "maxRampSlopePercent": 8.33,
    "handrailSides": "any",
    "acceptedEntryDoorOperations": ["automatic_sliding", "automatic_swing", "powered_button", "manual_swing", "manual_sliding", "no_door"],
    "turningDiameterCm": 150
  },
  "settings": {
    "R01": "critical", "R02": "off", "R03": "critical", "R04": "critical", "R05": "critical",
    "R06": "critical", "R07": "important", "R08": "important", "R09": "important",
    "R10": "important", "R11": "off", "R12": "important", "R13": "preferred", "R14": "off"
  }
}
"""#

private func jsonObject(_ data: Data) throws -> NSDictionary {
    try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
}

@Suite("Needs profile body (08 §3)")
struct NeedsProfileBodyTests {
    /// The manual wheelchair template with the user's width filled in is exactly the 08 §3 example.
    var specBody: NeedsProfileBody {
        var body = ProfileTemplate.template(.manualWheelchair).makeBody()
        body.parameters.aidClearWidthCm = 80
        return body
    }

    @Test("Encodes to exactly the 08 §3 request body")
    func encodesSpecBody() throws {
        let encoded = try jsonObject(JSONEncoder().encode(specBody))
        let expected = try jsonObject(Data(spec083JSON.utf8))
        #expect(encoded == expected)
        #expect(Set(encoded.allKeys as? [String] ?? []) == ["schemaVersion", "catalogVersion", "templateKey", "parameters", "settings"])
    }

    @Test("Settings encode as a JSON object keyed by requirement id, not an array")
    func settingsIsObject() throws {
        let encoded = try jsonObject(JSONEncoder().encode(specBody))
        let settings = try #require(encoded["settings"] as? [String: String])
        #expect(settings["R01"] == "critical")
        #expect(settings.count == 14)
        let text = String(decoding: try JSONEncoder().encode(specBody), as: UTF8.self)
        #expect(text.contains(#""settings":{"#))
    }

    @Test("Decodes the 08 §3 body and round-trips")
    func decodesSpecBody() throws {
        let decoded = try JSONDecoder().decode(NeedsProfileBody.self, from: Data(spec083JSON.utf8))
        #expect(decoded == specBody)
        let again = try JSONDecoder().decode(NeedsProfileBody.self, from: JSONEncoder().encode(decoded))
        #expect(again == decoded)
    }

    @Test("Unset parameters and template key are sent as explicit null")
    func nullParameters() throws {
        let body = NeedsProfileBody(settings: [.r01: .critical])
        let encoded = try jsonObject(JSONEncoder().encode(body))
        #expect(encoded["templateKey"] is NSNull)
        let parameters = try #require(encoded["parameters"] as? NSDictionary)
        #expect(parameters.count == 6)
        #expect(parameters["maxSteps"] is NSNull)
        #expect(parameters["aidClearWidthCm"] is NSNull)
    }

    @Test("Unknown importance values are dropped, unknown requirement ids are kept")
    func tolerantDecoding() throws {
        let json = #"{"schemaVersion":"1.0","catalogVersion":"2027.01-1","templateKey":null,"parameters":{},"settings":{"R01":"critical","R02":"essential","R99":"important"}}"#
        let body = try JSONDecoder().decode(NeedsProfileBody.self, from: Data(json.utf8))
        #expect(body.settings == [.r01: .critical, RequirementID("R99"): .important])
        #expect(body.parameters == ProfileParameters())
    }

    @Test("A stored profile's name and id are never in the body")
    func storedProfileBodyHasNoName() throws {
        let profile = StoredProfile(name: "With Dad", body: specBody)
        let text = String(decoding: try JSONEncoder().encode(profile.body), as: UTF8.self)
        #expect(!text.contains("With Dad"))
        #expect(!text.contains(profile.id.uuidString))
    }
}

@Suite("Templates (08 §5)")
struct TemplateTests {
    /// 08 §5 table, column by column: R01…R14. c = critical, i = important, p = preferred, - = off.
    static let table: [ProfileTemplateKey: String] = [
        .manualWheelchair:      "c - c c c c i i i i - i p -",
        .poweredWheelchair:     "c - i c c c i i i i - i p p",
        .walkerRollator:        "c - p i c c - - i i i i p -",
        .cane:                  "- i - - - p - - - - p i - -",
        .crutches:              "i i p - i i - - - p i i p -",
        .limitedStaminaBalance: "i i p - i i - - - p c i p -",
        .stroller:              "c - p i c c - - i p - p p -",
        .custom:                "- - - - - - - - - - - - - -",
    ]

    /// `maxSteps`: 0 where the table says "critical (0)", nil for "user sets" and for cane/custom.
    static let maxSteps: [ProfileTemplateKey: Int?] = [
        .manualWheelchair: 0, .poweredWheelchair: 0, .walkerRollator: 0, .cane: nil,
        .crutches: nil, .limitedStaminaBalance: nil, .stroller: 0, .custom: nil,
    ]

    static func importance(_ code: Substring) -> Importance {
        switch code {
        case "c": .critical
        case "i": .important
        case "p": .preferred
        default: .off
        }
    }

    @Test("Every template matches the 08 §5 table", arguments: ProfileTemplateKey.allCases)
    func matchesTable(_ key: ProfileTemplateKey) throws {
        let template = ProfileTemplate.template(key)
        let codes = try #require(Self.table[key]).split(separator: " ")
        #expect(codes.count == 14)
        for (index, code) in codes.enumerated() {
            let id = RequirementID(String(format: "R%02d", index + 1))
            #expect(template.settings[id] == Self.importance(code), "\(key.rawValue) \(id)")
        }
        #expect(template.settings.count == 14)

        let p = template.parameters
        #expect(p.maxSteps == Self.maxSteps[key]!)
        #expect(p.aidClearWidthCm == nil, "width always starts empty")
        #expect(p.maxRampSlopePercent == 8.33)
        #expect(p.handrailSides == (key == .crutches ? .both : .any))
        #expect(p.turningDiameterCm == 150)
        #expect(p.acceptedEntryDoorOperations == ["automatic_sliding", "automatic_swing", "powered_button", "manual_swing", "manual_sliding", "no_door"])

        let body = template.makeBody()
        #expect(body.templateKey == key.rawValue)
        #expect(body.catalogVersion == "2026.11-1")
        #expect(body.schemaVersion == "1.0")
    }

    @Test("Templates are listed in table order and keys match 08 §5")
    func order() {
        #expect(ProfileTemplate.all.map(\.key.rawValue) == [
            "manual_wheelchair", "powered_wheelchair", "walker_rollator", "cane", "crutches",
            "limited_stamina_balance", "stroller", "custom",
        ])
    }

    @Test("Top three needs for the template cards")
    func topRequirements() {
        #expect(ProfileTemplate.template(.manualWheelchair).makeBody().topRequirements() == [.r01, .r03, .r04])
        #expect(ProfileTemplate.template(.limitedStaminaBalance).makeBody().topRequirements() == [.r11, .r01, .r02])
        #expect(ProfileTemplate.template(.custom).makeBody().topRequirements().isEmpty)
    }
}

@Suite("Catalog v1 (08 §4)")
struct CatalogTests {
    @Test("Fourteen requirements with scopes, parameters and editor groups")
    func catalog() {
        #expect(RequirementCatalog.version == "2026.11-1")
        #expect(RequirementCatalog.v1.map(\.id.rawValue) == (1...14).map { String(format: "R%02d", $0) })
        #expect(RequirementCatalog.requirements(in: .gettingIn).map(\.id) == [.r01, .r02, .r03, .r04, .r05, .r13])
        #expect(RequirementCatalog.requirements(in: .movingInside).map(\.id) == [.r06, .r09, .r10, .r12])
        #expect(RequirementCatalog.requirements(in: .facilities).map(\.id) == [.r07, .r08, .r11, .r14])
        #expect(RequirementCatalog.definition(.r06)?.scope == .place)
        #expect(RequirementCatalog.definition(.r09)?.scope == .route)
        #expect(RequirementCatalog.definition(.r14)?.scope == .facility)
        #expect(RequirementCatalog.definition(.r13)?.scope == .entrance)
        #expect(RequirementCatalog.definition(.r08)?.parameters == [.aidClearWidthCm])
    }
}

@Suite("Editing rules")
struct EditingRuleTests {
    @Test("Ranges: steps 0…20 whole numbers, widths 30…200 cm, slope 1…20 %, turning 50…300 cm")
    func ranges() {
        #expect(ProfileParameterKey.maxSteps.validate(0) == nil)
        #expect(ProfileParameterKey.maxSteps.validate(20) == nil)
        #expect(ProfileParameterKey.maxSteps.validate(21) == .outOfRange(0...20))
        #expect(ProfileParameterKey.maxSteps.validate(-1) == .outOfRange(0...20))
        #expect(ProfileParameterKey.maxSteps.validate(1.5) == .notWholeNumber)
        #expect(ProfileParameterKey.aidClearWidthCm.validate(0) == .outOfRange(30...200))
        #expect(ProfileParameterKey.aidClearWidthCm.validate(29.9) != nil)
        #expect(ProfileParameterKey.aidClearWidthCm.validate(30) == nil)
        #expect(ProfileParameterKey.aidClearWidthCm.validate(200) == nil)
        #expect(ProfileParameterKey.aidClearWidthCm.validate(200.5) != nil)
        #expect(ProfileParameterKey.maxRampSlopePercent.validate(0.5) != nil)
        #expect(ProfileParameterKey.maxRampSlopePercent.validate(8.33) == nil)
        #expect(ProfileParameterKey.maxRampSlopePercent.validate(20.1) != nil)
        #expect(ProfileParameterKey.turningDiameterCm.validate(49) != nil)
        #expect(ProfileParameterKey.turningDiameterCm.validate(300) == nil)
        #expect(ProfileParameterKey.turningDiameterCm.validate(.nan) == .notANumber)
    }

    @Test("Parsing accepts '.' and ',' decimals; empty means unset; garbage is rejected")
    func parsing() {
        #expect(ProfileParameterKey.maxRampSlopePercent.parse("8,33") == .success(8.33))
        #expect(ProfileParameterKey.maxRampSlopePercent.parse(" 8.33 ") == .success(8.33))
        #expect(ProfileParameterKey.aidClearWidthCm.parse("") == .success(nil))
        #expect(ProfileParameterKey.aidClearWidthCm.parse("0") == .failure(.outOfRange(30...200)))
        #expect(ProfileParameterKey.aidClearWidthCm.parse("abc") == .failure(.notANumber))
        #expect(ProfileParameterKey.aidClearWidthCm.parse("1e2") == .failure(.notANumber))
    }

    @Test("Parameter issues are reported per key")
    func issues() {
        let parameters = ProfileParameters(maxSteps: 25, aidClearWidthCm: 0, maxRampSlopePercent: 8.33, turningDiameterCm: 150)
        #expect(Set(parameters.issues.keys) == [.maxSteps, .aidClearWidthCm])
        #expect(!parameters.isValid)
        #expect(ProfileTemplate.template(.manualWheelchair).parameters.isValid)
    }

    @Test("Requirements switched on without their parameter are inactive")
    func inactiveRequirements() {
        // Manual wheelchair: width empty → R04 (critical) and R08/R09 (important) need it.
        var body = ProfileTemplate.template(.manualWheelchair).makeBody()
        #expect(body.inactiveRequirements == [.r04, .r08, .r09])
        body.parameters.aidClearWidthCm = 80
        #expect(body.inactiveRequirements.isEmpty)

        // Crutches: steps left to the user → R01 inactive; handrail never blocks R02.
        var crutches = ProfileTemplate.template(.crutches).makeBody()
        #expect(crutches.inactiveRequirements == [.r01])
        crutches.parameters.handrailSides = nil
        #expect(!crutches.inactiveRequirements.contains(.r02))

        // Off requirements are never reported; slope and turning diameter gate R03 and R14.
        var powered = ProfileTemplate.template(.poweredWheelchair).makeBody()
        powered.parameters.aidClearWidthCm = 90
        powered.parameters.maxRampSlopePercent = nil
        powered.parameters.turningDiameterCm = nil
        #expect(powered.inactiveRequirements == [.r03, .r14])
        #expect(ProfileTemplate.template(.custom).makeBody().inactiveRequirements.isEmpty)
    }
}
