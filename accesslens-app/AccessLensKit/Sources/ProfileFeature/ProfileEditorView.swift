import DesignSystem
import Domain
import SwiftUI

/// Needs profile editor (04 §5.2): grouped requirement rows with importance and parameters, name, Save/Cancel,
/// Delete. Fully offline: everything stays on this phone.
public struct ProfileEditorView: View {
    @Environment(ProfilesModel.self) private var profiles
    @Environment(\.dismiss) private var dismiss
    @State private var model: ProfileEditorModel
    @State private var confirmDelete = false
    @State private var showSlopeReference = false
    private let onFinish: () -> Void

    /// - Parameters:
    ///   - profile: the profile to edit, or a new draft from `ProfilesModel.draft(from:name:)`.
    ///   - isNew: true for a draft that has never been saved (hides Delete).
    ///   - onFinish: called after Save, Cancel or Delete (the default dismisses the presentation).
    public init(profile: StoredProfile, isNew: Bool, onFinish: (() -> Void)? = nil) {
        _model = State(initialValue: ProfileEditorModel(profile: profile, isNew: isNew))
        self.onFinish = onFinish ?? {}
    }

    public var body: some View {
        Form {
            nameSection
            ForEach(RequirementGroup.allCases, id: \.self) { group in
                Section {
                    ForEach(RequirementCatalog.requirements(in: group)) { definition in
                        RequirementRow(definition: definition, model: model, showSlopeReference: $showSlopeReference)
                    }
                } header: {
                    Text(ProfileStrings.group(group))
                        .foregroundStyle(Color.al.inkSecondary)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            Section {
                Text("Stored only on this phone. Change it anytime.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                if profiles.saveFailed {
                    Label {
                        Text("Couldn't save. Unlock your phone and try again.", bundle: .module)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(ColorToken.statusBarrier.color)
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.al.ink)
                }
            }
            if !model.isNew {
                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Text("Delete profile", bundle: .module)
                            .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                    }
                    .accessibilityIdentifier("profileEditor.delete")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .alHardScrollEdge(.top)
        .background(Color.al.canvas)
        .navigationTitle(model.isNew ? Text("New profile", bundle: .module) : Text("Edit profile", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    finish()
                } label: {
                    Text("Cancel", bundle: .module)
                }
                .accessibilityIdentifier("profileEditor.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    if let profile = model.makeProfile(), profiles.save(profile) { finish() }
                } label: {
                    Text("Save", bundle: .module)
                }
                .disabled(!model.isValid)
                .accessibilityIdentifier("profileEditor.save")
            }
        }
        .confirmationDialog(
            Text("Delete “\(model.original.name)”?", bundle: .module),
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                if profiles.delete(id: model.original.id) { finish() }
            } label: {
                Text("Delete profile", bundle: .module)
            }
            Button(role: .cancel) {} label: { Text("Cancel", bundle: .module) }
        } message: {
            Text("This removes the profile from this phone. It can't be undone.", bundle: .module)
        }
        .sheet(isPresented: $showSlopeReference) { SlopeReferenceSheet() }
    }

    private var nameSection: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                TextField(text: $model.name, prompt: Text(verbatim: "")) {
                    Text("Profile name", bundle: .module)
                }
                .background(alignment: .leading) {
                    if model.name.isEmpty {
                        Text("Profile name", bundle: .module)
                            .foregroundStyle(Color.al.inkSecondary)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                }
                .textContentType(.none)
                .autocorrectionDisabled()
                .frame(minHeight: HitArea.minimum)
                .accessibilityLabel(Text("Profile name", bundle: .module))
                .accessibilityIdentifier("profileEditor.name")
                if model.nameIsMissing {
                    InlineError(text: String(localized: "Give this profile a name, for example “Me”.", bundle: .module))
                }
            }
            if let template = model.original.body.template {
                Text("Based on: \(ProfileStrings.template(template)) template", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
            }
        } header: {
            Text("Name", bundle: .module).foregroundStyle(Color.al.inkSecondary)
        } footer: {
            Text("For example “Me” or “With Dad”. Only you see this name.", bundle: .module)
                .foregroundStyle(Color.al.inkSecondary)
        }
    }

    private func finish() {
        onFinish()
        dismiss()
    }
}

// MARK: - Requirement row

/// One requirement: label + importance, then its parameter control when it is on.
/// VoiceOver: "Steps I can manage at the entrance. Must-have. Maximum 0 steps. Adjustable." (04 §5.2) —
/// swiping up/down changes the importance; the parameter control follows as its own element.
struct RequirementRow: View {
    let definition: RequirementDefinition
    @Bindable var model: ProfileEditorModel
    @Binding var showSlopeReference: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var id: RequirementID { definition.id }
    private var label: String { ProfileStrings.requirement(id) }
    private var importance: Importance { model.importance(of: id) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            header
            if importance != .off {
                parameterControl
                if let key = missingParameter {
                    Label {
                        Text(ProfileStrings.needsParameter(key))
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.al.ink)
                    .accessibilityIdentifier("requirement.\(id.rawValue).needsParameter")
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
        return layout {
            Text(label)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(selection: Binding(get: { importance }, set: { model.setImportance($0, for: id) })) {
                ForEach([Importance.critical, .important, .preferred, .off], id: \.self) { level in
                    Text(ProfileStrings.importance(level)).tag(level)
                }
            } label: {
                Text(label)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Color.al.brand)
            .frame(minHeight: HitArea.minimum)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(accessibilityValue))
        .accessibilityHint(Text("Swipe up or down to change how much this matters.", bundle: .module))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.stepImportance(of: id, up: true)
            case .decrement: model.stepImportance(of: id, up: false)
            @unknown default: break
            }
        }
        .accessibilityActions {
            ForEach([Importance.critical, .important, .preferred, .off], id: \.self) { level in
                Button(ProfileStrings.importance(level)) { model.setImportance(level, for: id) }
            }
        }
        .accessibilityInputLabels([Text(label)])
        .accessibilityIdentifier("requirement.\(id.rawValue)")
    }

    /// "Must-have. Maximum 0 steps."
    private var accessibilityValue: String {
        var parts = [ProfileStrings.importance(importance)]
        if importance != .off {
            if let key = missingParameter {
                parts.append(ProfileStrings.needsParameter(key))
            } else if let summary = parameterSummary {
                parts.append(summary)
            }
        }
        return parts.joined(separator: ". ")
    }

    private var missingParameter: ProfileParameterKey? {
        guard model.inactiveRequirements.contains(id) else { return nil }
        return definition.parameters.first { !model.parameters.isSet($0) }
    }

    private var parameterSummary: String? {
        let p = model.parameters
        switch id {
        case .r01:
            return p.maxSteps.map { String(localized: "Maximum \($0) steps", bundle: .module) }
        case .r02:
            return ProfileStrings.handrail(model.handrailSides)
        case .r03:
            return p.maxRampSlopePercent.map { String(localized: "Maximum slope \(ProfileStrings.number($0)) percent", bundle: .module) }
        case .r04, .r08, .r09:
            return p.aidClearWidthCm.map { String(localized: "Your width \(ProfileStrings.number($0)) cm", bundle: .module) }
        case .r05:
            return String(localized: "\(model.acceptedDoorOperations.count) door types accepted", bundle: .module)
        case .r14:
            return p.turningDiameterCm.map { String(localized: "Turning space \(ProfileStrings.number($0)) cm", bundle: .module) }
        default:
            return nil
        }
    }

    @ViewBuilder
    private var parameterControl: some View {
        switch id {
        case .r01:
            StepsControl(model: model)
        case .r02:
            Picker(selection: $model.handrailSides) {
                ForEach(HandrailSidesRequirement.allCases, id: \.self) { sides in
                    Text(ProfileStrings.handrail(sides)).tag(sides)
                }
            } label: {
                Text("Handrail needed", bundle: .module)
            }
            .pickerStyle(.menu)
            .tint(Color.al.brand)
            .frame(minHeight: HitArea.minimum)
        case .r03:
            NumberField(key: .maxRampSlopePercent, model: model, title: String(localized: "My maximum ramp slope", bundle: .module), unit: "%") {
                Button {
                    showSlopeReference = true
                } label: {
                    Label {
                        Text("Reference values for ramp slopes", bundle: .module)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                }
                .buttonStyle(.borderless)
                .tint(Color.al.brand)
                .accessibilityIdentifier("profileEditor.slopeReference")
            }
        case .r04:
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                NumberField(key: .aidClearWidthCm, model: model, title: String(localized: "My width", bundle: .module), unit: "cm") { EmptyView() }
                Text("Your mobility aid's width plus room for your hands. Measure at the widest point (often the wheels or hand rims) and add a few centimetres on each side.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .r08, .r09:
            // The width is one global parameter; it is entered once, in "Entrance door wide enough".
            if let width = model.parameters.aidClearWidthCm {
                Text("Uses your width: \(ProfileStrings.number(width)) cm", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
            } else {
                Text("Enter your width under “Entrance door wide enough”.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .r05:
            NavigationLink {
                DoorOperationsView(model: model)
            } label: {
                InfoRow(
                    Text("Doors I can use", bundle: .module),
                    value: Text("\(model.acceptedDoorOperations.count) door types accepted", bundle: .module)
                )
                .frame(minHeight: HitArea.minimum)
            }
            .accessibilityIdentifier("profileEditor.doorOperations")
        case .r14:
            NumberField(key: .turningDiameterCm, model: model, title: String(localized: "Turning space I need (diameter)", bundle: .module), unit: "cm") { EmptyView() }
        default:
            EmptyView()
        }
    }
}

/// Stepper for R01 with an explicit "not set" state (crutches / limited stamina templates leave it to the user).
struct StepsControl: View {
    @Bindable var model: ProfileEditorModel

    var body: some View {
        Stepper {
            Group {
                if let steps = model.maxSteps {
                    Text("Maximum \(steps) steps", bundle: .module)
                } else {
                    Text("Number of steps not set", bundle: .module)
                }
            }
            .monospacedDigit()
            .foregroundStyle(Color.al.ink)
            .fixedSize(horizontal: false, vertical: true)
        } onIncrement: {
            model.incrementSteps()
        } onDecrement: {
            model.decrementSteps()
        }
        .frame(minHeight: HitArea.minimum)
        .accessibilityLabel(Text("Steps I can manage", bundle: .module))
        .accessibilityValue(model.maxSteps.map { Text("Maximum \($0) steps", bundle: .module) } ?? Text("Number of steps not set", bundle: .module))
        .accessibilityIdentifier("profileEditor.maxSteps")
    }
}

/// Decimal text field with a unit, inline validation and an optional trailing accessory (the slope info button).
struct NumberField<Accessory: View>: View {
    let key: ProfileParameterKey
    @Bindable var model: ProfileEditorModel
    let title: String
    let unit: String
    @ViewBuilder let accessory: Accessory
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.xs))
            layout {
                Text(title)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.xs) }
                HStack(spacing: Spacing.xs) {
                    // The system placeholder grey is below 4.5:1, so "Not set" is drawn by us in inkSecondary
                    // (5.7:1 on surface) behind an empty field; VoiceOver hears the empty value plus "Needs your …".
                    TextField(
                        text: Binding(get: { model.text(for: key) }, set: { model.setText($0, for: key) }),
                        prompt: Text(verbatim: "")
                    ) {
                        Text(verbatim: title)
                    }
                    .background(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing) {
                        if model.text(for: key).isEmpty {
                            Text("Not set", bundle: .module)
                                .foregroundStyle(Color.al.inkSecondary)
                                .accessibilityHidden(true)
                                .allowsHitTesting(false)
                        }
                    }
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                    .monospacedDigit()
                    .frame(minWidth: 64, minHeight: HitArea.minimum)
                    .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
                    .accessibilityLabel(Text(verbatim: "\(title), \(unitName)"))
                    .accessibilityIdentifier("profileEditor.\(key.rawValue)")
                    Text(verbatim: unit)
                        .foregroundStyle(Color.al.inkSecondary)
                        .accessibilityHidden(true)
                    accessory
                }
            }
            if let error = model.error(for: key) {
                InlineError(text: ProfileStrings.validation(error, for: key))
            }
        }
    }

    private var unitName: String {
        switch key.unit {
        case .percent: String(localized: "percent", bundle: .module)
        case .centimetres: String(localized: "centimetres", bundle: .module)
        case .steps, nil: String(localized: "steps", bundle: .module)
        }
    }
}

/// Inline validation message: glyph + text, never colour alone.
struct InlineError: View {
    let text: String

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(ColorToken.statusBarrier.color)
        }
        .font(.footnote)
        .foregroundStyle(Color.al.ink)
    }
}

/// R05 parameter: which entrance door types the user can use.
struct DoorOperationsView: View {
    @Bindable var model: ProfileEditorModel

    var body: some View {
        Form {
            Section {
                ForEach(AcceptedDoorOperation.allCases, id: \.self) { operation in
                    Toggle(isOn: Binding(
                        get: { model.isDoorOperationAccepted(operation) },
                        set: { model.setDoorOperation(operation, accepted: $0) }
                    )) {
                        Text(ProfileStrings.doorOperation(operation))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .tint(ColorToken.statusMeets.color)
                    .frame(minHeight: HitArea.minimum)
                }
            } footer: {
                Text("Entrances whose only door is one you can't use count as a barrier for “Not a revolving-only entrance”.", bundle: .module)
                    .foregroundStyle(Color.al.inkSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .navigationTitle(Text("Doors I can use", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Reference values for ramp slopes with jurisdiction and source (04 §5.2, 08 §5). Not a compliance claim.
struct SlopeReferenceSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text(ProfileStrings.adaSlopeReference)
                    Text(ProfileStrings.turkeySlopeReference)
                    Text("These are reference values, not a guarantee of what you can use.", bundle: .module)
                        .font(.body.weight(.semibold))
                }
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.m)
            }
            .background(Color.al.canvas)
            .navigationTitle(Text("Ramp slope references", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done", bundle: .module) }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview("Editor — manual wheelchair") {
    let model = ProfilesModel(store: InMemoryProfileStore())
    NavigationStack {
        ProfileEditorView(profile: model.draft(from: .template(.manualWheelchair), name: "Me"), isNew: true)
    }
    .environment(model)
}
