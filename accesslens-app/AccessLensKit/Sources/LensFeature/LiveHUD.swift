import DesignSystem
import Domain
import SpatialKit
import SwiftUI

struct LiveStatusChip: View {
    let live: LiveLensController

    var body: some View {
        let status = live.status
        HStack(spacing: Spacing.xxs) {
            Circle().fill(dotColor(status)).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(LiveText.statusTitle(status)).font(.caption.weight(.bold)).lineLimit(1)
            if live.lastCloudIsFixture, live.cloud != .off {
                Image(systemName: "play.rectangle").accessibilityLabel(L("Demo result"))
            }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .frame(minHeight: HitArea.minimum)
        .background(.black.opacity(0.6), in: Capsule())
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lens.live.status")
    }

    private func dotColor(_ s: LiveLensController.Status) -> Color {
        switch s {
        case .live: .green
        case .liveLocalOnly, .liveCloudLimited, .trackingLimited, .cloudOnly, .starting: .yellow
        case .paused: .gray
        case .unavailable: .red
        }
    }
}
