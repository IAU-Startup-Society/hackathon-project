import SwiftUI

/// Label/value row that wraps instead of truncating and stacks at accessibility text sizes
/// (`LabeledContent` truncates in lists at large Dynamic Type sizes).
public struct InfoRow: View {
    private let title: Text
    private let value: Text
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ title: Text, value: Text) {
        self.title = title
        self.value = value
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s))
        layout {
            title
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.s) }
            value
                .foregroundStyle(Color.al.inkSecondary)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
