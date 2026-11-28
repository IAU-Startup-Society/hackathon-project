import DesignSystem
import Domain
import SwiftUI

/// "Needs profiles" screen under Me (04 §2): profiles with the active one marked, tap to make active, add, edit.
/// With no profile yet it shows the template picker (04 §4 "No profile → template picker").
/// Expects a `ProfilesModel` in the environment and a surrounding `NavigationStack`.
public struct ProfilesView: View {
    @Environment(ProfilesModel.self) private var profiles
    @State private var editing: EditorRequest?
    @State private var addingNew = false
    /// First profile: template → review (step 2 of 2), presented over the picker.
    @State private var firstDraft: StoredProfile?

    public init() {}

    public var body: some View {
        Group {
            if profiles.hasProfiles {
                list
            } else {
                TemplatePickerList { template in
                    firstDraft = profiles.draft(from: template, name: defaultName)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .navigationTitle(Text("Needs profiles", bundle: .module))
        .toolbar {
            if profiles.hasProfiles {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        addingNew = true
                    } label: {
                        Label {
                            Text("Add profile", bundle: .module)
                        } icon: {
                            Image(systemName: "plus")
                        }
                    }
                    .accessibilityIdentifier("profiles.add")
                }
            }
        }
        .sheet(item: $editing) { request in
            NavigationStack {
                ProfileEditorView(profile: request.profile, isNew: request.isNew)
            }
            .environment(profiles)
        }
        .sheet(isPresented: $addingNew) {
            NewProfileFlow(defaultName: defaultName)
                .environment(profiles)
        }
        .sheet(item: $firstDraft) { draft in
            NavigationStack {
                ProfileQuickSetupView(draft: draft) { firstDraft = nil }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { firstDraft = nil } label: { Text("Cancel", bundle: .module) }
                        }
                    }
            }
            .environment(profiles)
        }
    }

    private var list: some View {
        List {
            Section {
                ForEach(profiles.profiles) { profile in
                    ProfileRow(
                        profile: profile,
                        isActive: profile.id == profiles.activeProfileID,
                        onActivate: { profiles.setActive(id: profile.id) },
                        onEdit: { editing = EditorRequest(profile: profile, isNew: false) }
                    )
                }
            } footer: {
                Text("The active profile is used for personal results on the map and on place pages. Stored only on this phone.", bundle: .module)
                    .foregroundStyle(Color.al.inkSecondary)
            }
        }
        .listStyle(.insetGrouped)
    }

    private var defaultName: String {
        profiles.hasProfiles
            ? String(localized: "Profile \(profiles.profiles.count + 1)", bundle: .module)
            : String(localized: "Me", bundle: .module)
    }
}

struct EditorRequest: Identifiable {
    let profile: StoredProfile
    let isNew: Bool
    var id: UUID { profile.id }
}

/// Profile row: the whole row makes the profile active; a separate Edit button opens the editor.
/// "Active" is shown as a glyph and text, never by colour alone.
struct ProfileRow: View {
    let profile: StoredProfile
    let isActive: Bool
    let onActivate: () -> Void
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
        layout {
            Button(action: onActivate) {
                HStack(alignment: .center, spacing: Spacing.s) {
                    IconTile(
                        systemImage: profile.body.template.map(ProfileStrings.templateSymbol) ?? "person.fill",
                        tint: isActive ? Color.al.onAccent : Color.al.ink,
                        fill: isActive ? Color.al.accent : Color.al.subtle, size: 44
                    )
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(profile.name)
                            .font(.headline)
                            .foregroundStyle(Color.al.ink)
                        if isActive {
                            Label { Text("Active", bundle: .module) } icon: { Image(systemName: "checkmark.circle.fill") }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.al.ink)
                        }
                        if let template = profile.body.template {
                            Text("Based on: \(ProfileStrings.template(template)) template", bundle: .module)
                                .font(.footnote)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: HitArea.minimum, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isActive ? .isSelected : [])
            .accessibilityHint(isActive ? Text(verbatim: "") : Text("Makes this the active profile.", bundle: .module))
            .accessibilityIdentifier("profiles.row.\(profile.name)")

            Button(action: onEdit) {
                Text("Edit", bundle: .module)
                    .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
            }
            .buttonStyle(.borderless)
            .tint(Color.al.brand)
            .accessibilityLabel(Text("Edit \(profile.name)", bundle: .module))
            .accessibilityInputLabels([Text("Edit", bundle: .module), Text("Edit \(profile.name)", bundle: .module)])
            .accessibilityIdentifier("profiles.edit.\(profile.name)")
        }
    }
}

/// Add flow: template picker, then the editor before anything is saved (04 §5.1).
struct NewProfileFlow: View {
    let defaultName: String
    @Environment(ProfilesModel.self) private var profiles
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StoredProfile?

    var body: some View {
        NavigationStack {
            TemplatePickerList { template in
                draft = profiles.draft(from: template, name: defaultName)
            }
            .scrollContentBackground(.hidden)
            .background(Color.al.canvas)
            .navigationTitle(Text("New profile", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel", bundle: .module) }
                }
            }
            .navigationDestination(item: $draft) { draft in
                ProfileQuickSetupView(draft: draft) { dismiss() }
            }
        }
    }
}

#Preview("No profile yet") {
    NavigationStack { ProfilesView() }
        .environment(ProfilesModel(store: InMemoryProfileStore()))
}

#Preview("Two profiles") {
    let me = StoredProfile(name: "Me", body: ProfileTemplate.template(.manualWheelchair).makeBody())
    let dad = StoredProfile(name: "With Dad", body: ProfileTemplate.template(.walkerRollator).makeBody())
    NavigationStack { ProfilesView() }
        .environment(ProfilesModel(store: InMemoryProfileStore(profiles: [me, dad], activeProfileID: me.id)))
}

/// Me-tab section linking to `ProfilesView` (04 §2 "Me → needs profiles"): the active profile is the first thing on
/// Me, as an identity card. Lives here so its strings stay in this module's catalog; the app target only places it
/// inside its `List`.
public struct NeedsProfilesSection: View {
    @Environment(ProfilesModel.self) private var profiles

    public init() {}

    public var body: some View {
        Section {
            NavigationLink {
                ProfilesView()
            } label: {
                HStack(spacing: Spacing.m) {
                    if let active = profiles.activeProfile {
                        IconTile(
                            systemImage: active.body.template.map(ProfileStrings.templateSymbol) ?? "person.fill",
                            tint: Color.al.onAccent, fill: Color.al.accent, size: 52
                        )
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text("Needs profiles", bundle: .module)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.al.inkSecondary)
                            Text("For: \(active.name)", bundle: .module)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Color.al.ink)
                            if let template = active.body.template {
                                Text("Based on: \(ProfileStrings.template(template)) template", bundle: .module)
                                    .font(.footnote)
                                    .foregroundStyle(Color.al.inkSecondary)
                            }
                        }
                    } else {
                        IconTile(systemImage: "person.crop.circle.badge.plus", size: 52)
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text("Needs profiles", bundle: .module)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.al.inkSecondary)
                            Text("Not set up", bundle: .module)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Color.al.ink)
                            Text("Get personal results on the map and on place pages.", bundle: .module)
                                .font(.footnote)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Spacing.xs)
                .frame(minHeight: HitArea.minimum)
            }
            .accessibilityIdentifier("me.needsProfiles")
        } footer: {
            Text("Stored only on this phone. Change it anytime.", bundle: .module)
                .foregroundStyle(Color.al.inkSecondary)
        }
    }
}
