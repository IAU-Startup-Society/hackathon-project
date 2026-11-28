import SwiftUI

/// Shared layout for empty and error states: scrollable so every text size up to AX5 stays readable
/// (the system `ContentUnavailableView` truncates its description at accessibility sizes).
struct StateLayout<Actions: View>: View {
    let title: String
    let message: String?
    let systemImage: String
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.m) {
                Image(systemName: systemImage)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                    .frame(width: 72, height: 72)
                    .background(Color.al.subtle, in: Circle())
                    .accessibilityHidden(true)
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.al.ink)
                    .accessibilityAddTraits(.isHeader)
                if let message {
                    Text(message)
                        .font(.body)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                actions
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.xl * 2)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Empty state (04 §4).
public struct EmptyStateView: View {
    private let title: String
    private let message: String?
    private let systemImage: String

    public init(title: String, message: String? = nil, systemImage: String = "tray") {
        self.title = title
        self.message = message
        self.systemImage = systemImage
    }

    public var body: some View {
        StateLayout(title: title, message: message, systemImage: systemImage) { EmptyView() }
    }
}

/// Error state with a Retry button (04 §4, §8).
public struct ErrorStateView: View {
    private let title: String
    private let message: String?
    private let retry: (() -> Void)?

    public init(title: String, message: String? = nil, retry: (() -> Void)? = nil) {
        self.title = title
        self.message = message
        self.retry = retry
    }

    public var body: some View {
        StateLayout(title: title, message: message, systemImage: "exclamationmark.icloud") {
            if let retry {
                Button(action: retry) {
                    Text("Retry", bundle: .module)
                }
                .buttonStyle(ALButtonStyle(.primary, fullWidth: false))
                .padding(.top, Spacing.xs)
            }
        }
    }
}

/// "Demo fixture" label — mandatory on every fixture item (README rule 3, 04 §4). Redesign: a neutral tag with a
/// flask glyph (lime is reserved for brand and selection, never a data claim); it stays visible on every fixture.
public struct FixtureLabel: View {
    public init() {}

    public var body: some View {
        HStack(spacing: Spacing.xxs) {
            Image(systemName: "flask")
                .accessibilityHidden(true)
            Text("Demo fixture", bundle: .module)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.al.ink)
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, Spacing.xxs)
        .background(Color.al.subtle, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.al.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Demo fixture, not real data", bundle: .module))
    }
}

#Preview("States") {
    VStack {
        FixtureLabel()
        EmptyStateView(title: "No places with info here yet")
        ErrorStateView(title: "Couldn't load places", message: "Check your connection.") {}
    }
}
