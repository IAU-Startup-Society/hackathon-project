import APIClient
import DesignSystem
import Domain
import ProfileFeature
import SwiftUI

/// Me tab, Phase 01: session info and the build badge (05 §6). Profiles and settings arrive in Phase 03.
struct MeView: View {
    let configuration: AppConfiguration
    let dataSource: AppDependencies.DataSource
    @Environment(\.authService) private var authService
    @State private var user: CurrentUser?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    InfoRow(Text("Session"), value: Text(user.map { roleText($0.role) } ?? String(localized: "Not signed in")))
                } header: {
                    Text("Account").foregroundStyle(Color.al.inkSecondary)
                }

                Section {
                    BuildBadge(configuration: configuration)
                    InfoRow(Text("Version"), value: Text(verbatim: Self.versionText))
                    InfoRow(Text("Data"), value: Text(dataSource == .live ? String(localized: "AccessLens service") : String(localized: "Demo fixtures")))
                } header: {
                    Text("This build").foregroundStyle(Color.al.inkSecondary)
                }

                // Phase 03. Placed last for now: see the hand-off note on the Me-tab audit tolerance.
                NeedsProfilesSection()

                // In-app language override (ADR-017, 2026-11-27).
                LanguageSection()
            }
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
