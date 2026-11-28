import Domain
import Foundation
import SwiftUI
import Testing
@testable import RouteFeature

/// Renders the route screens with the labelled fixture service to PNGs for review. Runs only when
/// `ROUTE_SNAPSHOT_DIR` is set (pass `TEST_RUNNER_ROUTE_SNAPSHOT_DIR=<dir>` to xcodebuild); otherwise it does nothing.
@MainActor
struct RouteSnapshotTests {
    static var directory: URL? {
        ProcessInfo.processInfo.environment["ROUTE_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    @Test func renderScreens() async throws {
        guard let directory = Self.directory else { return }
        RouteText.useLanguage("en")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let verified = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService())
        await verified.load()
        verified.toID = FixtureIndoor.restroomID
        await verified.plan(profile: Profiles.stepFree)

        let alternative = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService())
        await alternative.load()
        alternative.fromID = FixtureIndoor.lobbyID
        alternative.toID = FixtureIndoor.roomID
        await alternative.plan(profile: Profiles.fewSteps)

        let blockedService = FakeIndoorService(graphs: [Sample.graph], reports: [])
        let blocked = RouteFlowModel(placeID: Sample.place, service: blockedService)
        await blocked.load()
        blocked.fromID = Sample.a
        blocked.toID = Sample.b
        await blocked.plan(profile: Profiles.stepFree)

        let changedService = FakeIndoorService()
        let changed = RouteFlowModel(placeID: FixtureIndoor.placeID, service: changedService)
        await changed.load()
        changed.fromID = FixtureIndoor.lobbyID
        changed.toID = FixtureIndoor.lowerCorridorID
        await changed.plan(profile: Profiles.stepFree)
        await changedService.replaceReports(placeID: FixtureIndoor.placeID, FixtureIndoor.reports())
        await changed.refreshReports()

        let photo: (UUID, UUID) -> Void = { _, _ in }
        try render(RouteEntryCardPreview(model: verified), "01-entry-card", height: 360)
        try render(RoutePlannerView(model: verified, openTourStop: photo, scrolls: false), "02-planner", height: 900)
        try render(RouteResultView(model: verified, openTourStop: photo, scrolls: false), "03-result-verified", height: 2000)
        try render(RouteResultView(model: alternative, openTourStop: photo, scrolls: false), "04-result-alternative", height: 2400)
        try render(RouteResultView(model: blocked, openTourStop: photo, scrolls: false), "05-result-no-compatible", height: 1100)
        try render(RouteResultView(model: changed, openTourStop: photo, scrolls: false), "06-result-conditions-changed", height: 1500)
        try render(RouteNavigationView(model: verified, openTourStop: photo, scrolls: false), "07-navigation-locating", height: 1300)
        RouteText.useLanguage("tr")
        try render(RouteResultView(model: verified, openTourStop: photo, scrolls: false), "08-result-verified-tr", height: 2000)
        RouteText.useLanguage("en")
        try render(ReportRowsPreview(model: verified), "09-reports", height: 900)
    }

    private func render(_ view: some View, _ name: String, height: CGFloat) throws {
        let renderer = ImageRenderer(content: view.frame(width: 393, height: height).background(Color(uiColor: .systemBackground)))
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else { Issue.record("render failed: \(name)"); return }
        try data.write(to: Self.directory!.appendingPathComponent("\(name).png"))
    }
}

/// The entry card as it appears on the place page (the real `RouteEntryView` loads through the environment).
private struct RouteEntryCardPreview: View {
    let model: RouteFlowModel
    var body: some View {
        VStack { RouteEntryCard(model: model, openTourStop: nil) }.padding()
    }
}

/// Report rows outside `List` (UIKit-backed lists do not render in `ImageRenderer`).
private struct ReportRowsPreview: View {
    let model: RouteFlowModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(RouteText.reportsTitle).font(.title2.bold())
            Text(RouteText.reportsExplanation).font(.subheadline)
            ForEach(model.reports?.items ?? []) { report in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(RouteText.category(report.category)).font(.body.weight(.semibold))
                        Spacer()
                        if report.isTest { TestReportLabel() }
                    }
                    Text(RoutePresentation.location(report, graph: model.graph)).font(.subheadline)
                    ReportStateBadge(state: report.state)
                    Text(RouteText.reportedAt(report.reportedAt.routeTimestamp)).font(.footnote)
                    if report.corroborations > 0 { Text(RouteText.corroborations(report.corroborations)).font(.footnote) }
                }
                Divider()
            }
            Spacer()
        }
        .padding()
    }
}
