import DesignSystem
import Domain
import SwiftUI

/// A pager over the route stops with "View photo" (the photo viewer itself lives in TourFeature; the app target
/// supplies `openTourStop`). Previous / Next buttons, so it works without swiping and with reduced motion.
struct JourneyPreviewView: View {
    let steps: [StepDisplay]
    let openTourStop: ((UUID, UUID) -> Void)?
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Spacing.m) {
            if steps.isEmpty {
                Text(RouteText.noPhoto).foregroundStyle(Color.al.inkSecondary)
            } else {
                Text(RouteText.stepOf(index + 1, steps.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.al.inkSecondary)
                    .accessibilityIdentifier("previewPosition")
                TabView(selection: $index) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { offset, step in
                        page(step).tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: Spacing.s) {
                    Button { move(-1) } label: { Label(RouteText.previous, systemImage: "chevron.backward") }
                        .buttonStyle(.routeSecondary)
                        .disabled(index == 0)
                    Button { move(1) } label: { Label(RouteText.next, systemImage: "chevron.forward") }
                        .buttonStyle(.routeSecondary)
                        .disabled(index >= steps.count - 1)
                }
            }
            Text(RouteText.disclaimer)
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.m)
        .background(Color.al.canvas)
        .navigationTitle(RouteText.previewTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func move(_ delta: Int) {
        let target = min(max(index + delta, 0), steps.count - 1)
        if reduceMotion { index = target } else { withAnimation(.easeInOut(duration: 0.25)) { index = target } }
    }

    private func page(_ step: StepDisplay) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(step.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.al.ink)
                    .accessibilityAddTraits(.isHeader)
                if let floor = step.floorLabel {
                    Text(RouteText.floor(floor)).font(.subheadline).foregroundStyle(Color.al.inkSecondary)
                }
                Text(step.instruction).font(.body).foregroundStyle(Color.al.ink)
                ForEach(step.assessments) { AssessmentRowView(item: $0) }
                if let stop = step.tourStop, let openTourStop {
                    Button {
                        openTourStop(stop.tourID, stop.nodeID)
                    } label: {
                        Label(RouteText.viewPhoto, systemImage: "photo")
                    }
                    .buttonStyle(.routePrimary)
                    .accessibilityIdentifier("previewViewPhoto")
                } else {
                    Label(RouteText.noPhoto, systemImage: "photo.badge.exclamationmark")
                        .font(.subheadline)
                        .foregroundStyle(Color.al.inkSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .alCard()
        }
    }
}
