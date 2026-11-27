import DesignSystem
import SwiftUI

/// In-app language choice (founder decision 2026-11-27, ADR-017): System / Türkçe / English.
/// Writes the per-app `AppleLanguages` override — the same mechanism as iOS Settings → Apps → AccessLens → Language —
/// so every module's string catalog switches consistently. iOS applies it at the next launch.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, tr, en
    var id: String { rawValue }

    private static let key = "AppleLanguages"

    /// The override stored in this app's own defaults domain (not the global device list).
    static func stored(defaults: UserDefaults = .standard, bundleID: String? = Bundle.main.bundleIdentifier) -> AppLanguage {
        guard let bundleID,
              let list = defaults.persistentDomain(forName: bundleID)?[key] as? [String],
              let first = list.first
        else { return .system }
        if first.hasPrefix("tr") { return .tr }
        if first.hasPrefix("en") { return .en }
        return .system
    }

    static func store(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        switch language {
        case .system: defaults.removeObject(forKey: key)
        case .tr, .en: defaults.set([language.rawValue], forKey: key)
        }
    }

    /// Language the running process actually uses for its strings.
    static var running: String { Bundle.main.preferredLocalizations.first ?? "en" }

    /// Whether the stored choice differs from what this launch shows.
    func needsRelaunch(running: String = AppLanguage.running) -> Bool {
        switch self {
        case .system: false
        case .tr, .en: !running.hasPrefix(rawValue)
        }
    }
}

struct LanguageSection: View {
    @State private var choice: AppLanguage = AppLanguage.stored()

    var body: some View {
        Section {
            Picker(selection: $choice) {
                Text("Phone language").tag(AppLanguage.system)
                Text(verbatim: "Türkçe").tag(AppLanguage.tr)
                Text(verbatim: "English").tag(AppLanguage.en)
            } label: {
                Text("Language")
            }
            .pickerStyle(.menu)
            .frame(minHeight: HitArea.minimum)
            .accessibilityIdentifier("languagePicker")
            .onChange(of: choice) { _, new in AppLanguage.store(new) }
        } header: {
            Text("Language").foregroundStyle(Color.al.inkSecondary)
        } footer: {
            Group {
                if choice.needsRelaunch() {
                    Text("Close AccessLens completely and open it again to switch the language.")
                } else {
                    Text("Phone language follows your iPhone's settings.")
                }
            }
            .foregroundStyle(Color.al.inkSecondary)
        }
    }
}
