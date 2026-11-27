import Domain
import Foundation
import Testing
@testable import ProfileFeature

private struct FailingStore: ProfileStore {
    struct Failure: Error {}
    func loadProfiles() -> [StoredProfile] { [] }
    func save(_ profile: StoredProfile) throws { throw Failure() }
    func delete(id: UUID) throws { throw Failure() }
    func activeProfileID() -> UUID? { nil }
    func setActiveProfileID(_ id: UUID?) throws { throw Failure() }
}

@MainActor
@Suite("Profiles model")
struct ProfilesModelTests {
    @Test("First saved profile becomes active; switching and deleting update the active profile")
    func activeProfile() {
        let store = InMemoryProfileStore()
        let model = ProfilesModel(store: store)
        #expect(!model.hasProfiles)
        #expect(model.activeProfile == nil)
        #expect(model.activeProfileBody == nil)

        let me = model.draft(from: .template(.manualWheelchair), name: "Me")
        #expect(model.profiles.isEmpty, "a draft is not saved")
        #expect(model.save(me))
        #expect(model.activeProfileID == me.id)
        #expect(store.activeProfileID() == me.id)

        let dad = model.draft(from: .template(.walkerRollator), name: "With Dad")
        model.save(dad)
        #expect(model.activeProfileID == me.id, "saving another profile does not switch")
        model.setActive(id: dad.id)
        #expect(model.activeProfile?.name == "With Dad")
        #expect(model.activeProfileBody?.templateKey == "walker_rollator")
        #expect(store.activeProfileID() == dad.id)

        model.delete(id: dad.id)
        #expect(model.profiles.map(\.id) == [me.id])
        #expect(model.activeProfileID == me.id)
        model.delete(id: me.id)
        #expect(model.activeProfile == nil)
    }

    @Test("Loads stored profiles; without a stored active id the first one is active")
    func loadsFromStore() {
        let a = StoredProfile(name: "A", body: ProfileTemplate.template(.cane).makeBody())
        let b = StoredProfile(name: "B", body: ProfileTemplate.template(.stroller).makeBody())
        #expect(ProfilesModel(store: InMemoryProfileStore(profiles: [a, b])).activeProfileID == a.id)
        #expect(ProfilesModel(store: InMemoryProfileStore(profiles: [a, b], activeProfileID: b.id)).activeProfileID == b.id)
    }

    @Test("Saving updates updatedAt and replaces by id")
    func replace() {
        let clock = Date(timeIntervalSince1970: 2_000_000_000)
        let model = ProfilesModel(store: InMemoryProfileStore(), now: { clock })
        var me = model.draft(from: .template(.cane), name: "Me")
        model.save(me)
        me.name = "Me (cane)"
        model.save(me)
        #expect(model.profiles.count == 1)
        #expect(model.profiles[0].name == "Me (cane)")
        #expect(model.profiles[0].updatedAt == clock)
    }

    @Test("A failed write is reported and nothing changes in memory")
    func failure() {
        let model = ProfilesModel(store: FailingStore())
        #expect(!model.save(model.draft(from: .template(.cane), name: "Me")))
        #expect(model.saveFailed)
        #expect(model.profiles.isEmpty)
    }
}

@MainActor
@Suite("Profile editor model")
struct ProfileEditorModelTests {
    let en = Locale(identifier: "en_US")
    let tr = Locale(identifier: "tr_TR")

    func draft(_ key: ProfileTemplateKey = .manualWheelchair) -> StoredProfile {
        StoredProfile(name: "Me", body: ProfileTemplate.template(key).makeBody())
    }

    @Test("Prefills from the template and shows width-dependent needs as inactive")
    func prefill() {
        let editor = ProfileEditorModel(profile: draft(), isNew: true, locale: en)
        #expect(editor.slopeText == "8.33")
        #expect(editor.widthText == "")
        #expect(editor.turningText == "150")
        #expect(editor.maxSteps == 0)
        #expect(editor.inactiveRequirements == [.r04, .r08, .r09])
        #expect(editor.isValid)
        #expect(ProfileEditorModel(profile: draft(), isNew: true, locale: tr).slopeText == "8,33")
    }

    @Test("Invalid values are rejected inline and block saving (width 0)")
    func invalidWidth() {
        let editor = ProfileEditorModel(profile: draft(), isNew: true, locale: en)
        editor.widthText = "0"
        #expect(editor.error(for: .aidClearWidthCm) == .outOfRange(30...200))
        #expect(!editor.isValid)
        #expect(editor.makeProfile() == nil)
        editor.widthText = "80"
        #expect(editor.error(for: .aidClearWidthCm) == nil)
        let profile = try? #require(editor.makeProfile())
        #expect(profile?.body.parameters.aidClearWidthCm == 80)
        #expect(profile?.body.inactiveRequirements.isEmpty == true)
    }

    @Test("Turkish decimal comma is accepted")
    func turkishComma() {
        let editor = ProfileEditorModel(profile: draft(), isNew: true, locale: tr)
        editor.slopeText = "6,25"
        #expect(editor.makeProfile()?.body.parameters.maxRampSlopePercent == 6.25)
    }

    @Test("An empty name blocks saving; the name is trimmed")
    func name() {
        let editor = ProfileEditorModel(profile: draft(), isNew: true, locale: en)
        editor.name = "   "
        #expect(editor.nameIsMissing)
        #expect(editor.makeProfile() == nil)
        editor.name = "  With Dad "
        #expect(editor.makeProfile()?.name == "With Dad")
    }

    @Test("Steps stepper stays within 0…20 and starts from 0 when unset")
    func steps() {
        let editor = ProfileEditorModel(profile: draft(.crutches), isNew: true, locale: en)
        #expect(editor.maxSteps == nil)
        #expect(editor.inactiveRequirements.contains(.r01))
        editor.decrementSteps()
        #expect(editor.maxSteps == nil)
        editor.incrementSteps()
        #expect(editor.maxSteps == 0)
        for _ in 0..<30 { editor.incrementSteps() }
        #expect(editor.maxSteps == 20)
        editor.decrementSteps()
        #expect(editor.maxSteps == 19)
        #expect(!editor.inactiveRequirements.contains(.r01))
    }

    @Test("Importance steps up and down for the VoiceOver adjustable action")
    func importanceSteps() {
        let editor = ProfileEditorModel(profile: draft(), isNew: true, locale: en)
        #expect(editor.importance(of: .r13) == .preferred)
        editor.stepImportance(of: .r13, up: true)
        #expect(editor.importance(of: .r13) == .important)
        editor.stepImportance(of: .r13, up: true)
        editor.stepImportance(of: .r13, up: true)
        #expect(editor.importance(of: .r13) == .critical)
        for _ in 0..<5 { editor.stepImportance(of: .r13, up: false) }
        #expect(editor.importance(of: .r13) == .off)
    }

    @Test("Door operations keep catalog order; template key and catalog version are kept")
    func doorsAndMetadata() {
        let editor = ProfileEditorModel(profile: draft(), isNew: false, locale: en)
        editor.setDoorOperation(.revolving, accepted: true)
        editor.setDoorOperation(.manualSwing, accepted: false)
        let body = editor.body
        #expect(body.parameters.acceptedEntryDoorOperations == ["automatic_sliding", "automatic_swing", "powered_button", "manual_sliding", "revolving", "no_door"])
        #expect(body.templateKey == "manual_wheelchair")
        #expect(body.catalogVersion == RequirementCatalog.version)
    }
}

@Suite("Profile strings")
struct ProfileStringsTests {
    @Test("Every requirement, importance and template has a label")
    func labels() {
        for definition in RequirementCatalog.v1 {
            #expect(!ProfileStrings.requirement(definition.id).isEmpty)
        }
        #expect(Set(Importance.allCases.map(ProfileStrings.importance)).count == 4)
        #expect(Set(ProfileTemplateKey.allCases.map(ProfileStrings.template)).count == 8)
    }

    @Test("Literal percent signs survive localization")
    func percentSign() {
        let text = ProfileStrings.adaSlopeReference
        #expect(text.contains("1:12"))
        #expect(text.contains("%"))
        #expect(!text.contains("%%"))
    }
}
