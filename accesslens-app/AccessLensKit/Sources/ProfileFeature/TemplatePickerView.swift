import DesignSystem
import Domain
import SwiftUI

/// Template picker (04 §5.1): one card per starting template with its three most important needs.
/// Choosing a template opens the editor; nothing is saved until the user taps Save there.
/// Creating a profile is the consent moment for this (likely health) data, so the footer says plainly where it goes
/// (10 §4, ADR-014).
struct TemplatePickerList: View {
    let onPick: (ProfileTemplate) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack(spacing: Spacing.s) {
                        StepProgress(current: 1, total: 2)
                        Text("Step 1 of 2", bundle: .module)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.al.inkSecondary)
                    }
                    Text("How do you get around?", bundle: .module)
                        .font(.alPageTitle)
                        .foregroundStyle(Color.al.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Pick the starting point closest to how you get around. You'll see and can change every need before saving.", bundle: .module)
                        .font(.body)
                        .foregroundStyle(Color.al.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: Spacing.s) {
                    ForEach(ProfileTemplate.all) { template in
                        TemplateCard(template: template) { onPick(template) }
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Label {
                        Text("Stored only on this phone. Change it anytime.", bundle: .module)
                    } icon: {
                        Image(systemName: "lock.fill")
                    }
                    .font(.footnote.weight(.semibold))
                    Text("Your needs describe your body's access needs. They stay on this phone and are sent only to calculate results, never stored on our server. Templates are starting points, not medical advice.", bundle: .module)
                        .font(.footnote)
                }
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Spacing.page)
            .padding(.vertical, Spacing.m)
        }
        .alHardScrollEdge(.bottom)
        .background(Color.al.canvas)
        .accessibilityIdentifier("templatePicker")
    }
}

/// One starting point: symbol tile, name, its most important needs, chevron. The whole card is one button.
struct TemplateCard: View {
    let template: ProfileTemplate
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Spacing.s) {
                IconTile(systemImage: ProfileStrings.templateSymbol(template.key), size: 44)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(ProfileStrings.template(template.key))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.al.ink)
                    let body = template.makeBody()
                    let top = body.topRequirements(limit: 3)
                    if top.isEmpty {
                        Text("Start with everything set to Not needed and choose yourself.", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(Color.al.inkSecondary)
                    } else {
                        ForEach(top, id: \.self) { id in
                            Text("\(ProfileStrings.importance(body.importance(of: id))): \(ProfileStrings.requirement(id))", bundle: .module)
                                .font(.subheadline)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.al.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.m)
            .frame(minHeight: HitArea.minimum)
            .alSurface()
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Opens the editor with this starting point.", bundle: .module))
        .accessibilityIdentifier("template.\(template.key.rawValue)")
    }
}

#Preview("Template picker") {
    NavigationStack {
        TemplatePickerList { _ in }
            .navigationTitle("Needs profiles")
    }
}
