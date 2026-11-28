import DesignSystem
import Domain
import SwiftUI

/// "For: Me" chip that switches the active profile (04 §5.2). Explore and PlaceFeature cannot import ProfileFeature,
/// so the app target places this chip and wires it with values and closures (or with `init(model:onManage:)`).
public struct ProfileSwitcherChip: View {
    private let profiles: [StoredProfile]
    private let activeID: UUID?
    private let onSelect: (UUID) -> Void
    private let onManage: () -> Void

    /// - Parameters:
    ///   - profiles: profiles to offer, in display order.
    ///   - activeID: the active profile's id, or nil when none is set.
    ///   - onSelect: called with the chosen profile's id.
    ///   - onManage: opens profile management (e.g. pushes `ProfilesView`); also used when there is no profile yet.
    public init(profiles: [StoredProfile], activeID: UUID?, onSelect: @escaping (UUID) -> Void, onManage: @escaping () -> Void) {
        self.profiles = profiles
        self.activeID = activeID
        self.onSelect = onSelect
        self.onManage = onManage
    }

    /// Convenience: reads and switches the shared `ProfilesModel`.
    public init(model: ProfilesModel, onManage: @escaping () -> Void) {
        self.init(profiles: model.profiles, activeID: model.activeProfileID, onSelect: { model.setActive(id: $0) }, onManage: onManage)
    }

    private var active: StoredProfile? { activeID.flatMap { id in profiles.first { $0.id == id } } }

    public var body: some View {
        Group {
            if let active {
                Menu {
                    Picker(selection: Binding(get: { active.id }, set: onSelect)) {
                        ForEach(profiles) { profile in
                            Text(profile.name).tag(profile.id)
                        }
                    } label: {
                        Text("Profile", bundle: .module)
                    }
                    Divider()
                    Button(action: onManage) {
                        Label {
                            Text("Manage needs profiles", bundle: .module)
                        } icon: {
                            Image(systemName: "slider.horizontal.3")
                        }
                    }
                } label: {
                    chipLabel(Text("For: \(active.name)", bundle: .module), systemImage: "person.crop.circle")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel(Text("For: \(active.name)", bundle: .module))
                .accessibilityHint(Text("Switch the profile used for personal results.", bundle: .module))
            } else {
                Button(action: onManage) {
                    chipLabel(Text("Set your needs", bundle: .module), systemImage: "plus.circle.fill", prominent: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Set up a needs profile for personal results.", bundle: .module))
            }
        }
        .accessibilityIdentifier("profileSwitcherChip")
    }

    /// `prominent`: the "Set your needs" call to action in the primary-action colours (white on charcoal 17.69:1;
    /// lime on charcoal in dark mode), so it reads as an action, not as a lime "selected" state.
    private func chipLabel(_ title: Text, systemImage: String, prominent: Bool = false) -> some View {
        HStack(spacing: Spacing.xxs) {
            Image(systemName: systemImage).accessibilityHidden(true)
            title.fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(prominent ? Color.al.onBrand : Color.al.ink)
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .frame(minHeight: HitArea.minimum)
        .background(prominent ? Color.al.brand : Color.al.surface, in: Capsule())
        // The lime call to action needs no outline; the neutral chip keeps a hairline.
        .overlay(Capsule().strokeBorder(prominent ? Color.clear : Color.al.separator, lineWidth: 1).accessibilityHidden(true))
        .contentShape(Capsule())
    }
}

#Preview("Chip") {
    let me = StoredProfile(name: "Me", body: ProfileTemplate.template(.manualWheelchair).makeBody())
    let dad = StoredProfile(name: "With Dad", body: ProfileTemplate.template(.walkerRollator).makeBody())
    VStack(spacing: Spacing.m) {
        ProfileSwitcherChip(profiles: [me, dad], activeID: me.id, onSelect: { _ in }, onManage: {})
        ProfileSwitcherChip(profiles: [], activeID: nil, onSelect: { _ in }, onManage: {})
    }
    .padding()
    .background(Color.al.canvas)
}
