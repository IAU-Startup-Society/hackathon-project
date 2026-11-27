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

    public init() {}

    public var body: some View {
        Group {
            if profiles.hasProfiles {
                list
            } else {
                TemplatePickerList { template in
                    editing = EditorRequest(profile: profiles.draft(from: template, name: defaultName), isNew: true)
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
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isActive ? Color.al.brand : Color.al.ink)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(profile.name)
                            .font(.headline)
                            .foregroundStyle(Color.al.ink)
                        if isActive {
                            Text("Active", bundle: .module)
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
            .navigationTitle(Text("Choose a starting point", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel", bundle: .module) }
                }
            }
            .navigationDestination(item: $draft) { draft in
                ProfileEditorView(profile: draft, isNew: true, onFinish: { dismiss() })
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

/// Me-tab section linking to `ProfilesView` (04 §2 "Me → needs profiles"). Lives here so its strings stay in this
/// module's catalog; the app target only places it inside its `List`.
public struct NeedsProfilesSection: View {
    @Environment(ProfilesModel.self) private var profiles

    public init() {}

    public var body: some View {
        Section {
            NavigationLink {
                ProfilesView()
            } label: {
                InfoRow(
                    Text("Needs profiles", bundle: .module),
                    value: profiles.activeProfile.map { Text("For: \($0.name)", bundle: .module) } ?? Text("Not set up", bundle: .module)
                )
                .frame(minHeight: HitArea.minimum)
            }
            .accessibilityIdentifier("me.needsProfiles")
        } header: {
            Text("Your needs", bundle: .module).foregroundStyle(Color.al.inkSecondary)
        } footer: {
            Text("Stored only on this phone. Change it anytime.", bundle: .module)
                .foregroundStyle(Color.al.inkSecondary)
        }
    }
}
