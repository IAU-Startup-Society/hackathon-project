import DesignSystem
import Domain
import SwiftUI

/// Guided profile creation, step 2 of 2 (docs/ui-redesign/05 §6): after choosing a starting point, the person sees
/// a short summary of what the template turns on, names the profile and saves — or opens the full editor.
/// Nothing here changes the template's values: Save stores exactly the draft the editor would have started from,
/// and template numbers are labelled as defaults, never as measurements of the person.
struct ProfileQuickSetupView: View {
    @Environment(ProfilesModel.self) private var profiles
    @State private var draft: StoredProfile
    @State private var customizing = false
    private let onFinish: () -> Void

    init(draft: StoredProfile, onFinish: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.onFinish = onFinish
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                header
                nameField
                ForEach([Importance.critical, .important, .preferred], id: \.self) { level in
                    let ids = requirements(level)
                    if !ids.isEmpty { group(level, ids: ids) }
                }
                if !draft.body.inactiveRequirements.isEmpty {
                    InlineNotice(
                        Text("Some needs use your own measurements (like your width). They stay off until you add them under Customize.", bundle: .module),
                        systemImage: "ruler"
                    )
                }
                Text("Stored only on this phone. Change it anytime.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                // At the end of the content, not sticky: on a review step you pass everything you confirm, and no
                // row is ever half-covered by a bar.
                actions
            }
            .padding(.horizontal, Spacing.page)
            .padding(.vertical, Spacing.m)
        }
        .background(Color.al.canvas)
        .navigationTitle(Text("Review your needs", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $customizing) {
            // Cancel / title / Save as in the stand-alone editor; a back button too would crowd and clip the title.
            ProfileEditorView(profile: draftWithName, isNew: true, onFinish: onFinish)
                .navigationBarBackButtonHidden()
        }
    }

    private var draftWithName: StoredProfile {
        var copy = draft
        copy.name = trimmedName
        return copy
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                StepProgress(current: 2, total: 2)
                Text("Step 2 of 2", bundle: .module)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.al.inkSecondary)
            }
            if let template = draft.body.template {
                IconTile(systemImage: ProfileStrings.templateSymbol(template), tint: Color.al.onAccent, fill: Color.al.accent, size: 52)
            }
            Text("Review your needs", bundle: .module)
                .font(.alPageTitle)
                .foregroundStyle(Color.al.ink)
                .accessibilityAddTraits(.isHeader)
            if let template = draft.body.template {
                Text("Starting point: \(ProfileStrings.template(template)). Numbers below are template defaults, not measurements of you.", bundle: .module)
                    .font(.body)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Profile name", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.al.ink)
            TextField(text: $draft.name, prompt: Text("For example “Me”", bundle: .module).foregroundStyle(Color.al.inkSecondary)) {
                Text("Profile name", bundle: .module)
            }
            .autocorrectionDisabled()
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: HitArea.primary)
            .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Color.al.border, lineWidth: 1))
            .accessibilityIdentifier("profileReview.name")
            Text("Only you see this name.", bundle: .module)
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
        }
    }

    private func requirements(_ level: Importance) -> [RequirementID] {
        RequirementCatalog.v1.map(\.id).filter { draft.body.importance(of: $0) == level }
    }

    private func group(_ level: Importance, ids: [RequirementID]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(ProfileStrings.importanceGroup(level))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.al.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                    if index > 0 { Hairline().padding(.vertical, Spacing.s) }
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(ProfileStrings.requirement(id))
                            .font(.body)
                            .foregroundStyle(Color.al.ink)
                        if draft.body.inactiveRequirements.contains(id),
                           let key = RequirementCatalog.definition(id)?.parameters.first(where: { !draft.body.parameters.isSet($0) }) {
                            Text(ProfileStrings.needsParameter(key))
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(ColorToken.statusGaps.color)
                        } else if let value = ProfileSummaryText.parameter(id, body: draft.body) {
                            Text("Default: \(value)", bundle: .module)
                                .font(.footnote)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
            .alCard()
        }
    }

    private var actions: some View {
        VStack(spacing: Spacing.xs) {
            Button {
                if profiles.save(draftWithName) { onFinish() }
            } label: {
                Text("Save profile", bundle: .module)
            }
            .buttonStyle(.alPrimary)
            .disabled(trimmedName.isEmpty)
            .accessibilityIdentifier("profileReview.save")
            Button {
                customizing = true
            } label: {
                Text("Customize every need", bundle: .module)
            }
            .buttonStyle(.alSecondary)
            .accessibilityIdentifier("profileReview.customize")
            if profiles.saveFailed {
                Text("Couldn't save. Unlock your phone and try again.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.ink)
            }
        }
        .padding(.top, Spacing.xs)
    }
}

/// Short parameter values, in the editor's wording ("Maximum 0 steps").
enum ProfileSummaryText {
    static func parameter(_ id: RequirementID, body: NeedsProfileBody) -> String? {
        let p = body.parameters
        switch id {
        case .r01: return p.maxSteps.map { String(localized: "Maximum \($0) steps", bundle: .module) }
        case .r02: return p.handrailSides.map { ProfileStrings.handrail($0) }
        case .r03: return p.maxRampSlopePercent.map { String(localized: "Maximum slope \(ProfileStrings.number($0)) percent", bundle: .module) }
        case .r04, .r08, .r09: return p.aidClearWidthCm.map { String(localized: "Your width \(ProfileStrings.number($0)) cm", bundle: .module) }
        case .r05: return p.acceptedEntryDoorOperations.map { String(localized: "\($0.count) door types accepted", bundle: .module) }
        case .r14: return p.turningDiameterCm.map { String(localized: "Turning space \(ProfileStrings.number($0)) cm", bundle: .module) }
        default: return nil
        }
    }
}

#Preview("Review — manual wheelchair") {
    let model = ProfilesModel(store: InMemoryProfileStore())
    NavigationStack {
        ProfileQuickSetupView(draft: model.draft(from: ProfileTemplate.template(.manualWheelchair), name: "Me")) {}
    }
    .environment(model)
}
