import DesignSystem
import Domain
import SwiftUI

/// The route result: headline per status, constraints applied, the steps (only for a route), the separate
/// alternative, blockers in plain words with the blocked path as a greyed explanation, version / as-of and the
/// disclaimer. Polls the reports while visible and offers "Conditions changed — re-check route".
struct RouteResultView: View {
    @Bindable var model: RouteFlowModel
    let openTourStop: ((UUID, UUID) -> Void)?
    /// False only for snapshot rendering (`ImageRenderer` cannot draw a `ScrollView`).
    var scrolls = true
    @State private var showNavigation = false
    @State private var showPreview = false
    @State private var reportTarget: ReportFormTarget?

    var page: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            if let result = model.result {
                if model.conditionsChanged { changedBanner }
                header(result)
                Text(RoutePresentation.constraintsLine(result.constraints))
                    .font(.subheadline)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("routeConstraints")
                content(result)
                meta(result)
            }
            Text(RouteText.disclaimer)
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("routeDisclaimer")
        }
        .padding(Spacing.m)
    }

    var body: some View {
        Group {
            if scrolls { ScrollView { page } } else { page }
        }
        .background(Color.al.canvas)
        .navigationTitle(RouteText.resultTitle)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refreshReports() }
        .task { await model.pollReports() }
        .navigationDestination(isPresented: $showNavigation) {
            RouteNavigationView(model: model, openTourStop: openTourStop)
        }
        .navigationDestination(isPresented: $showPreview) {
            JourneyPreviewView(steps: model.instructionSteps, openTourStop: openTourStop)
        }
        .sheet(item: $reportTarget) { target in
            ReportFormView(model: model, initialTarget: target.target)
        }
    }

    private var changedBanner: some View {
        Button {
            Task { await model.replan() }
        } label: {
            Label(RouteText.conditionsChanged, systemImage: "arrow.clockwise")
        }
        .buttonStyle(.routePrimary)
        .accessibilityIdentifier("conditionsChanged")
    }

    private func header(_ result: RouteResult) -> some View {
        let tone = RoutePresentation.tone(result.status)
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Image(systemName: RoutePresentation.toneSymbol(tone))
                    .foregroundStyle(tone.token.color)
                    .accessibilityHidden(true)
                Text(RoutePresentation.headline(result.status))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("routeHeadline")
            }
            if let subline = RoutePresentation.subline(result) {
                Text(subline).font(.subheadline).foregroundStyle(Color.al.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            if let name = model.plannedProfileName {
                Text(RouteText.forProfile(name)).font(.footnote).foregroundStyle(Color.al.inkSecondary)
            }
            if result.isFixture { FixtureLabel() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(tone.token.color, lineWidth: 2))
    }

    @ViewBuilder
    private func content(_ result: RouteResult) -> some View {
        let steps = RoutePresentation.instructionSteps(result, graph: model.graph)
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                RouteSectionTitle(text: RouteText.stepsHeading)
                if let plan = result.route {
                    Text(summary(plan)).font(.footnote).foregroundStyle(Color.al.inkSecondary)
                }
                SchematicTag()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(steps) { step in
                        StepRowView(step: step, isLast: step.position == steps.last?.position, openTourStop: openTourStop)
                    }
                }
            }
            .alCard()
            actions(steps)
        }
        if let alternative = RoutePresentation.alternativeSteps(result, graph: model.graph) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                RouteSectionTitle(text: RouteText.alternativeHeading)
                Text(RouteText.alternativeExplanation)
                    .font(.subheadline)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let plan = result.alternative {
                    Text(summary(plan)).font(.footnote).foregroundStyle(Color.al.inkSecondary)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(alternative) { step in
                        StepRowView(step: step, isLast: step.position == alternative.last?.position, openTourStop: openTourStop)
                    }
                }
            }
            .alCard()
            .accessibilityIdentifier("routeAlternative")
        }
        if result.status == .noCompatibleRoute {
            blockers(result)
        }
    }

    private func summary(_ plan: RoutePlan) -> String {
        var line = RouteText.routeSummary(stops: plan.steps.count, floorChanges: plan.floorChanges)
        if let length = plan.lengthM { line += " · " + RouteText.recordedLength(RoutePresentation.format(length, unit: nil) + " m") }
        return line
    }

    private func actions(_ steps: [StepDisplay]) -> some View {
        VStack(spacing: Spacing.s) {
            Button { showNavigation = true } label: { Label(RouteText.startNavigation, systemImage: "figure.roll") }
                .buttonStyle(.routePrimary)
                .accessibilityIdentifier("startNavigation")
            Button { showPreview = true } label: { Label(RouteText.previewJourney, systemImage: "photo.on.rectangle") }
                .buttonStyle(.routeSecondary)
            Button {
                reportTarget = ReportFormTarget(target: nil)
            } label: {
                Label(RouteText.reportProblem, systemImage: "exclamationmark.bubble")
            }
            .buttonStyle(.routeSecondary)
        }
    }

    private func blockers(_ result: RouteResult) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            RouteSectionTitle(text: RouteText.blockersHeading)
            ForEach(RoutePresentation.blockerSentences(result, graph: model.graph), id: \.self) { sentence in
                Label {
                    Text(sentence).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: AssessmentRowStyle.mismatch.symbol).foregroundStyle(ColorToken.statusBarrier.color)
                }
                .font(.subheadline)
                .foregroundStyle(Color.al.ink)
            }
            let names = RoutePresentation.blockedPathNames(result, graph: model.graph)
            if !names.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(RouteText.blockedPathHeading)
                        .font(.footnote.weight(.semibold))
                    // A single greyed line of names, deliberately not numbered steps: this is not a route.
                    Text(names.joined(separator: " – "))
                        .font(.footnote)
                }
                .foregroundStyle(Color.al.inkSecondary)
                .padding(Spacing.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.al.canvas, in: RoundedRectangle(cornerRadius: Radius.card / 1.6))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("blockedPath")
            }
        }
        .alCard()
    }

    private func meta(_ result: RouteResult) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(RouteText.graphVersion(result.graphVersion))
            Text(RouteText.conditionsAsOf(result.asOf.routeTimestamp))
            if let updated = model.reportsUpdatedAt {
                Text(RouteText.updated(updated.routeTimestamp))
            }
        }
        .font(.footnote)
        .foregroundStyle(Color.al.inkSecondary)
        .accessibilityElement(children: .combine)
    }
}

/// Item for the report sheet (`nil` target = let the user choose).
struct ReportFormTarget: Identifiable {
    let id = UUID()
    let target: BarrierReportTarget?
}
