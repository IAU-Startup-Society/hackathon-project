import APIClient
import DesignSystem
import Domain
import ProfileFeature
import SwiftUI

/// Me tab: the active needs profile, language, account and — last — build details (05 §6, redesign 05 §6).
struct MeView: View {
    let configuration: AppConfiguration
    let dataSource: AppDependencies.DataSource
    @Environment(\.authService) private var authService
    @State private var user: CurrentUser?

    var body: some View {
        NavigationStack {
            List {
                // Redesign (docs/ui-redesign/05 §6): who I am and what I need first; settings next; the build and
                // backend details (presenter/developer information) last.
                NeedsProfilesSection()
                    .listRowBackground(Color.al.surface)

                // In-app language override (ADR-017, 2026-11-27).
                LanguageSection()
                    .listRowBackground(Color.al.surface)

                Section {
                    InfoRow(Text("Session"), value: Text(user.map { roleText($0.role) } ?? String(localized: "Not signed in")))
                        .frame(minHeight: HitArea.minimum)
                } header: {
                    Text("Account").font(.subheadline.weight(.semibold)).foregroundStyle(Color.al.inkSecondary).textCase(nil)
                }
                .listRowBackground(Color.al.surface)

                Section {
                    // One compact row: presenter information, not a settings list.
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        BuildBadge(configuration: configuration)
                        (Text("Version") + Text(verbatim: " \(Self.versionText) · ")
                            + Text(dataSource == .live ? String(localized: "AccessLens service") : String(localized: "Demo fixtures")))
                            .font(.footnote)
                            .foregroundStyle(Color.al.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Spacing.xxs)
                } header: {
                    Text("This build").font(.subheadline.weight(.semibold)).foregroundStyle(Color.al.inkSecondary).textCase(nil)
                }
                .listRowBackground(Color.al.surface)
            }
            .listSectionSpacing(Spacing.l)
            .navigationTitle("Me")
            .scrollContentBackground(.hidden)
            .background(Color.al.canvas)
            .task { user = try? await authService.ensureSession() }
        }
    }

    private func roleText(_ role: UserRole) -> String {
        switch role {
        case .guest, .viewer: String(localized: "Guest")
        case .contributor: String(localized: "Contributor")
        case .verifier, .moderator, .admin: String(localized: "Team member")
        case .unknown: String(localized: "Signed in")
        }
    }

    static var versionText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

/// "DEMO · tunnel" + host, so the presenter can see which backend the build talks to.
struct BuildBadge: View {
    let configuration: AppConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: configuration.badgeTitle)
                .font(.subheadline.weight(.semibold).monospaced())
                .foregroundStyle(Color.al.ink)
            if let host = configuration.badgeHost {
                Text(verbatim: host)
                    .font(.footnote.monospaced())
                    .foregroundStyle(Color.al.inkSecondary)
                    .textSelection(.enabled)
            } else {
                Label {
                    Text("API URL not set for this build")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(ColorToken.statusBarrier.color)
                }
                .font(.footnote)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("buildBadge")
    }
}
