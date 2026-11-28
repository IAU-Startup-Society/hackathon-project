import DesignSystem
import Domain
import SwiftUI

/// The cloud-analysis permission (10 §5 item 3, App Store 5.1.2(i)): a separate choice from the information notice,
/// stored on this device only, changeable at any time. It is given *for a provider*: when the server switches to a
/// different provider, the app asks again.
public enum CloudConsentDecision: Equatable, Sendable {
    case undecided
    case allowed
    case declined
}

public protocol CloudConsentStoring: AnyObject {
    /// Provider id the user allowed (e.g. `gemini`), or `nil`.
    var allowedProviderId: String? { get set }
    var declined: Bool { get set }
    var safetyCardSeen: Bool { get set }
}

/// `UserDefaults`-backed store (per device; not synced, not sent anywhere).
public final class UserDefaultsConsentStore: CloudConsentStoring {
    private let defaults: UserDefaults
    private enum Key {
        static let allowed = "lens.cloudAnalysis.allowedProvider"
        static let declined = "lens.cloudAnalysis.declined"
        static let safety = "lens.safetyCard.seen"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var allowedProviderId: String? {
        get { defaults.string(forKey: Key.allowed) }
        set { defaults.set(newValue, forKey: Key.allowed) }
    }

    public var declined: Bool {
        get { defaults.bool(forKey: Key.declined) }
        set { defaults.set(newValue, forKey: Key.declined) }
    }

    public var safetyCardSeen: Bool {
        get { defaults.bool(forKey: Key.safety) }
        set { defaults.set(newValue, forKey: Key.safety) }
    }
}

/// In-memory store for tests and previews.
public final class InMemoryConsentStore: CloudConsentStoring {
    public var allowedProviderId: String?
    public var declined: Bool
    public var safetyCardSeen: Bool

    public init(allowedProviderId: String? = nil, declined: Bool = false, safetyCardSeen: Bool = false) {
        self.allowedProviderId = allowedProviderId
        self.declined = declined
        self.safetyCardSeen = safetyCardSeen
    }
}

extension CloudConsentStoring {
    func decision(for provider: AIProvider?) -> CloudConsentDecision {
        if declined { return .declined }
        guard let provider, let allowed = allowedProviderId else { return .undecided }
        return allowed == provider.rawValue ? .allowed : .undecided
    }
}

enum ConsentText {
    /// What happens to the photo, naming the server's provider (04 §5.5, 10 §5).
    static func body(for provider: AIProvider) -> String {
        switch provider {
        case .fixture:
            L("Demo mode: no photo is sent to a third party; results are recorded demo results. When you tap Capture for review, that one photo is sent to AccessLens and kept privately. Nothing is published unless you choose to.")
        case .gemini:
            L("When you tap Capture for review, that one photo is sent to AccessLens and processed by Google Gemini (an AI service) to suggest features. Nothing is published unless you choose to. Faces should not appear in the photo.")
        default:
            L("When you tap Capture for review, that one photo is sent to AccessLens and processed by \(LensText.providerName(provider)) (an AI service) to suggest features. Nothing is published unless you choose to. Faces should not appear in the photo.")
        }
    }
}

/// Cloud-analysis permission sheet. Choices: **Allow cloud analysis** / **Not now (manual mode)**.
struct ConsentSheet: View {
    let provider: AIProvider
    let onDecision: (Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Image(systemName: provider.isFixture ? "play.rectangle.on.rectangle" : "icloud.and.arrow.up")
                    .font(.largeTitle)
                    .foregroundStyle(Color.al.brand)
                    .accessibilityHidden(true)
                Text(provider.isFixture ? L("Demo mode analysis") : L("Cloud analysis"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if !provider.isFixture {
                    Label(L("AI service: \(LensText.providerName(provider))"), systemImage: "sparkles")
                        .font(.headline)
                        .accessibilityIdentifier("consent.provider")
                }
                Text(ConsentText.body(for: provider))
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("You can change this at any time from the Lens menu. Without it, you can still add features yourself."))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: Spacing.s) {
                    Button {
                        onDecision(true)
                    } label: {
                        Text(L("Allow cloud analysis")).frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("consent.allow")
                    Button {
                        onDecision(false)
                    } label: {
                        Text(L("Not now (manual mode)")).frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("consent.decline")
                }
                .padding(.top, Spacing.s)
            }
            .padding(Spacing.l)
        }
        .interactiveDismissDisabled()
    }
}

/// First-use safety card (10 §8, 04 §5.5). Also reachable from the Lens menu.
struct SafetyCard: View {
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Image(systemName: "exclamationmark.shield")
                    .font(.largeTitle)
                    .foregroundStyle(Color.al.brand)
                    .accessibilityHidden(true)
                Text(L("Before you scan"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(L("AccessLens shows information from the community and AI suggestions. It may be incomplete or out of date. Don't rely on it for navigation, to avoid obstacles, in emergencies, or where you could be harmed. Stop moving while you scan, and check on site."))
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("AccessLens is an information tool, not a navigation or safety device. A missing marker does not mean a path is clear."))
                    .font(.callout)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Lens uses the camera. On-device detection stays on your phone. A photo leaves it only when you tap Capture for review, or every few seconds if you turn on live cloud analysis."))
                    .font(.callout)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onContinue) {
                    Text(L("I understand")).frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("safety.continue")
                .padding(.top, Spacing.s)
            }
            .padding(Spacing.l)
        }
        .interactiveDismissDisabled()
    }
}

/// "Recorded demo result" — shown on every fixture result (honesty rule; 07 §5.1).
struct RecordedDemoBadge: View {
    var body: some View {
        Label(L("Recorded demo result"), systemImage: "play.rectangle")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, Spacing.xxs)
            // Neutral, like "Demo fixture": a recorded result is labelled, not highlighted (redesign 03 §5).
            .background(Color.al.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.al.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
            .foregroundStyle(Color.al.ink)
            .accessibilityElement(children: .combine)
    }
}

/// "Suggestion" / "Confirmed" chip.
struct ReviewChip: View {
    let finding: Finding

    var body: some View {
        let confirmed = finding.reviewState.isConfirmed
        Label(LensText.reviewLabel(finding), systemImage: confirmed ? "checkmark.circle.fill" : (finding.origin == .aiSuggested ? "sparkles" : "pencil"))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, Spacing.xxs)
            // Confirmed = verified status tint; a suggestion stays neutral (lime is not a data label).
            .background(confirmed ? ColorToken.statusMeets.color.opacity(0.16) : Color.al.subtle, in: Capsule())
            .foregroundStyle(Color.al.ink)
            .accessibilityElement(children: .combine)
    }
}
