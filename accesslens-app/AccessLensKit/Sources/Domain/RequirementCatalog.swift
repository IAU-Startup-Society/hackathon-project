import Foundation

/// Where a requirement is evaluated (08 §4).
public enum RequirementScope: String, Sendable, Hashable {
    /// Evaluated per entrance checkpoint, then the best entrance is chosen.
    case entrance
    /// Checkpoints marked as the main route.
    case route
    /// Exists-at-least-one semantics.
    case facility
    /// Place-level facts.
    case place
}

/// Editor sections (04 §5.2).
public enum RequirementGroup: String, CaseIterable, Sendable, Hashable {
    case gettingIn = "getting_in"
    case movingInside = "moving_inside"
    case facilities
}

/// One catalog requirement as data. Labels are localized by each feature from the stable `id`.
public struct RequirementDefinition: Sendable, Hashable, Identifiable {
    public let id: RequirementID
    public let scope: RequirementScope
    public let parameters: [ProfileParameterKey]
    public let group: RequirementGroup
}

/// Requirement catalog v1 (`catalogVersion 2026.11-1`, 08 §4). Evaluation logic lives in the backend engine;
/// the app only needs ids, scopes, parameters and the editor grouping.
public enum RequirementCatalog {
    public static let version = "2026.11-1"

    /// All requirements in catalog order (R01…R14).
    public static let v1: [RequirementDefinition] = [
        RequirementDefinition(id: .r01, scope: .entrance, parameters: [.maxSteps], group: .gettingIn),
        RequirementDefinition(id: .r02, scope: .entrance, parameters: [.handrailSides], group: .gettingIn),
        RequirementDefinition(id: .r03, scope: .entrance, parameters: [.maxRampSlopePercent], group: .gettingIn),
        RequirementDefinition(id: .r04, scope: .entrance, parameters: [.aidClearWidthCm], group: .gettingIn),
        RequirementDefinition(id: .r05, scope: .entrance, parameters: [.acceptedEntryDoorOperations], group: .gettingIn),
        RequirementDefinition(id: .r06, scope: .place, parameters: [], group: .movingInside),
        RequirementDefinition(id: .r07, scope: .facility, parameters: [], group: .facilities),
        RequirementDefinition(id: .r08, scope: .facility, parameters: [.aidClearWidthCm], group: .facilities),
        RequirementDefinition(id: .r09, scope: .route, parameters: [.aidClearWidthCm], group: .movingInside),
        RequirementDefinition(id: .r10, scope: .route, parameters: [], group: .movingInside),
        RequirementDefinition(id: .r11, scope: .facility, parameters: [], group: .facilities),
        RequirementDefinition(id: .r12, scope: .route, parameters: [], group: .movingInside),
        RequirementDefinition(id: .r13, scope: .entrance, parameters: [], group: .gettingIn),
        RequirementDefinition(id: .r14, scope: .facility, parameters: [.turningDiameterCm], group: .facilities),
    ]

    public static func definition(_ id: RequirementID) -> RequirementDefinition? {
        v1.first { $0.id == id }
    }

    /// Requirements of one editor section, in editor order (04 §5.2: R01–R05, R13 · R06, R09, R10, R12 · R07, R08, R11, R14).
    public static func requirements(in group: RequirementGroup) -> [RequirementDefinition] {
        v1.filter { $0.group == group }
    }
}

/// Template keys (08 §5). Stored only to show "Based on: … template"; never sent to analytics.
public enum ProfileTemplateKey: String, CaseIterable, Sendable, Hashable {
    case manualWheelchair = "manual_wheelchair"
    case poweredWheelchair = "powered_wheelchair"
    case walkerRollator = "walker_rollator"
    case cane
    case crutches
    case limitedStaminaBalance = "limited_stamina_balance"
    case stroller
    case custom
}

/// Provisional starting points (08 §5): product hypotheses to validate in co-design, not medical or regulatory
/// guidance. Templates only prefill; the user sees and can change every requirement before saving.
public struct ProfileTemplate: Sendable, Hashable, Identifiable {
    public let key: ProfileTemplateKey
    public let parameters: ProfileParameters
    public let settings: [RequirementID: Importance]

    public var id: ProfileTemplateKey { key }

    /// A fresh body for the editor, based on this template.
    public func makeBody() -> NeedsProfileBody {
        NeedsProfileBody(templateKey: key.rawValue, parameters: parameters, settings: settings)
    }

    /// Ramp prefill: 1:12 running slope (US 2010 ADA Standards maximum), shown with that label (08 §5).
    public static let referenceRampSlopePercent = 8.33
    public static let defaultTurningDiameterCm = 150.0

    public static func template(_ key: ProfileTemplateKey) -> ProfileTemplate {
        all.first { $0.key == key }!
    }

    /// Templates in picker order (08 §5 table columns).
    public static let all: [ProfileTemplate] = [
        make(.manualWheelchair, maxSteps: 0, settings: [
            .r01: .critical, .r02: .off, .r03: .critical, .r04: .critical, .r05: .critical, .r06: .critical,
            .r07: .important, .r08: .important, .r09: .important, .r10: .important, .r11: .off, .r12: .important,
            .r13: .preferred, .r14: .off,
        ]),
        make(.poweredWheelchair, maxSteps: 0, settings: [
            .r01: .critical, .r02: .off, .r03: .important, .r04: .critical, .r05: .critical, .r06: .critical,
            .r07: .important, .r08: .important, .r09: .important, .r10: .important, .r11: .off, .r12: .important,
            .r13: .preferred, .r14: .preferred,
        ]),
        make(.walkerRollator, maxSteps: 0, settings: [
            .r01: .critical, .r02: .off, .r03: .preferred, .r04: .important, .r05: .critical, .r06: .critical,
            .r07: .off, .r08: .off, .r09: .important, .r10: .important, .r11: .important, .r12: .important,
            .r13: .preferred, .r14: .off,
        ]),
        make(.cane, maxSteps: nil, settings: [
            .r01: .off, .r02: .important, .r03: .off, .r04: .off, .r05: .off, .r06: .preferred,
            .r07: .off, .r08: .off, .r09: .off, .r10: .off, .r11: .preferred, .r12: .important,
            .r13: .off, .r14: .off,
        ]),
        make(.crutches, maxSteps: nil, handrail: .both, settings: [
            .r01: .important, .r02: .important, .r03: .preferred, .r04: .off, .r05: .important, .r06: .important,
            .r07: .off, .r08: .off, .r09: .off, .r10: .preferred, .r11: .important, .r12: .important,
            .r13: .preferred, .r14: .off,
        ]),
        make(.limitedStaminaBalance, maxSteps: nil, settings: [
            .r01: .important, .r02: .important, .r03: .preferred, .r04: .off, .r05: .important, .r06: .important,
            .r07: .off, .r08: .off, .r09: .off, .r10: .preferred, .r11: .critical, .r12: .important,
            .r13: .preferred, .r14: .off,
        ]),
        make(.stroller, maxSteps: 0, settings: [
            .r01: .critical, .r02: .off, .r03: .preferred, .r04: .important, .r05: .critical, .r06: .critical,
            .r07: .off, .r08: .off, .r09: .important, .r10: .preferred, .r11: .off, .r12: .preferred,
            .r13: .preferred, .r14: .off,
        ]),
        make(.custom, maxSteps: nil, settings: Dictionary(uniqueKeysWithValues: RequirementCatalog.v1.map { ($0.id, Importance.off) })),
    ]

    private static func make(
        _ key: ProfileTemplateKey, maxSteps: Int?, handrail: HandrailSidesRequirement = .any,
        settings: [RequirementID: Importance]
    ) -> ProfileTemplate {
        ProfileTemplate(
            key: key,
            parameters: ProfileParameters(
                maxSteps: maxSteps,
                // Starts empty in every template: we do not guess wheelchair widths (08 §5).
                aidClearWidthCm: nil,
                maxRampSlopePercent: referenceRampSlopePercent,
                handrailSides: handrail,
                acceptedEntryDoorOperations: AcceptedDoorOperation.templateDefault.map(\.rawValue),
                turningDiameterCm: defaultTurningDiameterCm
            ),
            settings: settings
        )
    }
}
