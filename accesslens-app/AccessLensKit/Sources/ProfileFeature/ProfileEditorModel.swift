import Domain
import Foundation
import Observation

/// Editing state for one profile (04 §5.2). Numeric fields keep the user's text so an invalid value can be shown
/// inline ("width 0", 04 §4) without being applied; `makeProfile()` returns nil until everything is valid.
@MainActor
@Observable
public final class ProfileEditorModel {
    public let original: StoredProfile
    public let isNew: Bool

    public var name: String
    public var settings: [RequirementID: Importance]
    public var maxSteps: Int?
    public var widthText: String
    public var slopeText: String
    public var turningText: String
    public var handrailSides: HandrailSidesRequirement
    /// Accepted entrance door operations as raw values (unknown values from a newer app are kept).
    public var acceptedDoorOperations: Set<String>

    @ObservationIgnored private let locale: Locale

    public init(profile: StoredProfile, isNew: Bool, locale: Locale = .current) {
        original = profile
        self.isNew = isNew
        self.locale = locale
        let p = profile.body.parameters
        name = profile.name
        settings = profile.body.settings
        maxSteps = p.maxSteps
        widthText = p.aidClearWidthCm.map { ProfileStrings.number($0, locale: locale) } ?? ""
        slopeText = p.maxRampSlopePercent.map { ProfileStrings.number($0, locale: locale) } ?? ""
        turningText = p.turningDiameterCm.map { ProfileStrings.number($0, locale: locale) } ?? ""
        handrailSides = p.handrailSides ?? .any
        acceptedDoorOperations = Set(p.acceptedEntryDoorOperations ?? AcceptedDoorOperation.templateDefault.map(\.rawValue))
    }

    public func importance(of id: RequirementID) -> Importance { settings[id] ?? .off }

    public func setImportance(_ importance: Importance, for id: RequirementID) { settings[id] = importance }

    /// Moves one level up (towards Must-have) or down (towards Not needed); used by the VoiceOver adjustable action.
    public func stepImportance(of id: RequirementID, up: Bool) {
        let order: [Importance] = [.off, .preferred, .important, .critical]
        let index = order.firstIndex(of: importance(of: id)) ?? 0
        settings[id] = order[up ? min(index + 1, order.count - 1) : max(index - 1, 0)]
    }

    public func incrementSteps() {
        let range = ProfileParameterKey.maxSteps.allowedRange!
        maxSteps = min((maxSteps.map { $0 + 1 }) ?? 0, Int(range.upperBound))
    }

    public func decrementSteps() {
        guard let maxSteps else { return }
        self.maxSteps = max(maxSteps - 1, Int(ProfileParameterKey.maxSteps.allowedRange!.lowerBound))
    }

    public func text(for key: ProfileParameterKey) -> String {
        switch key {
        case .aidClearWidthCm: widthText
        case .maxRampSlopePercent: slopeText
        case .turningDiameterCm: turningText
        case .maxSteps: maxSteps.map(String.init) ?? ""
        case .handrailSides, .acceptedEntryDoorOperations: ""
        }
    }

    public func setText(_ text: String, for key: ProfileParameterKey) {
        switch key {
        case .aidClearWidthCm: widthText = text
        case .maxRampSlopePercent: slopeText = text
        case .turningDiameterCm: turningText = text
        case .maxSteps, .handrailSides, .acceptedEntryDoorOperations: break
        }
    }

    /// Inline validation error for a text field, if its current text is invalid.
    public func error(for key: ProfileParameterKey) -> ParameterValidationError? {
        if case .failure(let error) = key.parse(text(for: key)) { return error }
        return nil
    }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var nameIsMissing: Bool { trimmedName.isEmpty }

    public var isValid: Bool {
        !nameIsMissing && [ProfileParameterKey.aidClearWidthCm, .maxRampSlopePercent, .turningDiameterCm].allSatisfy { error(for: $0) == nil }
    }

    /// Parameters as currently entered; invalid text counts as unset.
    public var parameters: ProfileParameters {
        func value(_ key: ProfileParameterKey) -> Double? { try? key.parse(text(for: key)).get() }
        let known = Set(AcceptedDoorOperation.allCases.map(\.rawValue))
        // Keep the file stable: known operations in catalog order, then any unknown ones sorted.
        let doors = AcceptedDoorOperation.allCases.map(\.rawValue).filter(acceptedDoorOperations.contains)
            + acceptedDoorOperations.subtracting(known).sorted()
        return ProfileParameters(
            maxSteps: maxSteps,
            aidClearWidthCm: value(.aidClearWidthCm),
            maxRampSlopePercent: value(.maxRampSlopePercent),
            handrailSides: handrailSides,
            acceptedEntryDoorOperations: doors,
            turningDiameterCm: value(.turningDiameterCm)
        )
    }

    public var body: NeedsProfileBody {
        var body = original.body
        body.catalogVersion = RequirementCatalog.version
        body.parameters = parameters
        body.settings = settings
        return body
    }

    /// Requirements switched on that still need a parameter ("Needs your width").
    public var inactiveRequirements: Set<RequirementID> { body.inactiveRequirements }

    public func isDoorOperationAccepted(_ operation: AcceptedDoorOperation) -> Bool {
        acceptedDoorOperations.contains(operation.rawValue)
    }

    public func setDoorOperation(_ operation: AcceptedDoorOperation, accepted: Bool) {
        if accepted { acceptedDoorOperations.insert(operation.rawValue) } else { acceptedDoorOperations.remove(operation.rawValue) }
    }

    /// The profile to save, or nil while a value is invalid.
    public func makeProfile() -> StoredProfile? {
        guard isValid else { return nil }
        var profile = original
        profile.name = trimmedName
        profile.body = body
        return profile
    }
}
