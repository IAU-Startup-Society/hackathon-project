import Domain
import Foundation
import Testing
@testable import RouteFeature

// AccessPath presentation and model logic (no UI). Strings are asserted in English: every suite pins the language
// (the simulator may run in Turkish).

/// Every suite that checks text pins English first.
func english() { RouteText.useLanguage("en") }

extension Bundle {
    /// One language's `.lproj` of the RouteFeature resource bundle.
    static func module(routeLanguage code: String) -> Bundle? {
        let module = RouteText.moduleBundle
        return module.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:))
    }
}

enum Profiles {
    /// Wheelchair user: step-free (R01 critical, maxSteps 0) and 80 cm clear width (R09 critical).
    static let stepFree = StoredProfile(
        name: "Me",
        body: NeedsProfileBody(
            parameters: ProfileParameters(maxSteps: 0, aidClearWidthCm: 80),
            settings: [.r01: .critical, RequirementID("R09"): .critical]
        )
    )

    /// Up to 3 steps are fine (R01 critical) — the stair link becomes "unknown", not a mismatch.
    static let fewSteps = StoredProfile(
        name: "Dad",
        body: NeedsProfileBody(parameters: ProfileParameters(maxSteps: 3), settings: [.r01: .critical])
    )
}

enum Sample {
    static let place = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000b001")!
    static let a = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000c001")!
    static let b = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000c002")!
    static let edge = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000e001")!

    static let graph = IndoorGraph(
        placeID: place, graphVersionID: UUID(), version: 2, publishedAt: .now,
        nodes: [
            IndoorNode(id: a, type: .stairs, name: "Upper stairs", floorLevel: 0, floorLabel: "Ground"),
            IndoorNode(id: b, type: .entrance, name: "Lower entrance", floorLevel: -1, floorLabel: "-1"),
        ],
        edges: [IndoorEdge(id: edge, fromCheckpointID: a, toCheckpointID: b, mode: .stairs)],
        coverage: IndoorGraphCoverage(checkpoints: 2, connections: 1, floors: 2),
        isFixture: false
    )

    static func result(_ status: RouteStatus, route: RoutePlan? = nil, alternative: RoutePlan? = nil,
                       blockers: [RouteAssessment] = [], blockedPath: [UUID]? = nil, revision: String = "0") -> RouteResult {
        RouteResult(
            placeID: place, isFixture: false, graphVersionID: graph.graphVersionID, graphVersion: 2, reportsRevision: revision,
            status: status, route: route, alternative: alternative, blockers: blockers, blockedPath: blockedPath,
            constraints: [RouteAppliedConstraint(factor: .steps, requirementID: .r01, importance: .critical, limit: 0, unit: .count)],
            checkpoints: [
                RouteCheckpointRef(id: a, name: "Upper stairs", type: .stairs, floorLabel: "Ground",
                                   tourStop: RouteTourStop(tourID: UUID(), nodeID: UUID())),
                RouteCheckpointRef(id: b, name: "Lower entrance", type: .entrance, floorLabel: "-1"),
            ],
            asOf: .now
        )
    }

    static let stairsBlocker = RouteAssessment(
        subjectID: edge, factor: .steps, state: .conflict, severity: .critical, requirementID: .r01,
        reason: .stairsNotStepFree, limit: 0, unit: .count
    )

    static let stairsPlan = RoutePlan(kind: .withUnknowns, steps: [
        RouteStep(position: 1, checkpointID: a),
        RouteStep(position: 2, checkpointID: b, via: .init(connectionID: edge, fromCheckpointID: a, mode: .stairs), assessments: [stairsBlocker]),
    ])
}

struct RoutePresentationTests {
    init() { english() }

    @Test func headlinePerStatus() {
        #expect(RoutePresentation.headline(.verifiedRoute) == "Route with verified conditions for your needs")
        #expect(RoutePresentation.headline(.routeWithUnknowns) == "Possible route — some conditions are not verified")
        #expect(RoutePresentation.headline(.noCompatibleRoute) == "No route matches your needs in the mapped data")
        #expect(RoutePresentation.headline(.notConnected) == "These points are not connected in the mapped data yet")
        #expect(RoutePresentation.headline(.sameCheckpoint) == "Start and destination are the same checkpoint")
        #expect(RoutePresentation.headline(.unknown("future_status")) == "This app version can't show this route result")
        #expect(RoutePresentation.tone(.verifiedRoute) == .verified)
        #expect(RoutePresentation.tone(.noCompatibleRoute) == .blocked)
    }

    @Test func headlinesNeverPromiseSafety() {
        let statuses: [RouteStatus] = [.verifiedRoute, .routeWithUnknowns, .noCompatibleRoute, .notConnected, .sameCheckpoint, .unknown("x")]
        for status in statuses {
            let text = RoutePresentation.headline(status).lowercased()
            #expect(!text.contains("safe"))
            #expect(!text.contains("100%"))
            #expect(!text.contains("fully accessible"))
        }
        #expect(!RouteText.disclaimer.isEmpty)
    }

    @Test func assessmentStateMapsToRowStyle() {
        #expect(AssessmentRowStyle(.satisfied) == .verified)
        #expect(AssessmentRowStyle(.unverified) == .notVerified)
        #expect(AssessmentRowStyle(.conflict) == .mismatch)
        #expect(AssessmentRowStyle(.caveat) == .note)
        #expect(AssessmentRowStyle(.unknown("new")) == .note)
        // Every style has a symbol and a text label (no colour-only meaning).
        for style in [AssessmentRowStyle.verified, .notVerified, .mismatch, .note] {
            #expect(!style.symbol.isEmpty && !style.glyph.isEmpty && !style.label.isEmpty)
        }
    }

    @Test func assessmentTextUsesValueLimitAndUnit() {
        let width = RouteAssessment(subjectID: UUID(), factor: .clearWidth, state: .satisfied, severity: .critical,
                                    reason: .widthWithinLimit, value: .number(90), limit: 80, unit: .cm)
        let display = RoutePresentation.assessment(width)
        #expect(display.style == .verified)
        #expect(display.text == "Clear width 90 cm — enough for your 80 cm")
        #expect(display.secondary == "must have")
        #expect(display.accessibilityLabel == "Verified: Clear width 90 cm — enough for your 80 cm, must have")

        let unknown = RouteAssessment(subjectID: UUID(), factor: .clearWidth, state: .unverified, severity: .critical,
                                      reason: .widthUnknown, detail: .noMeasurement, limit: 80, unit: .cm)
        #expect(RoutePresentation.assessment(unknown).secondary == "must have · no measurement")

        let future = RouteAssessment(subjectID: UUID(), factor: .unknown("x"), state: .caveat, severity: .info, reason: RouteReason("NEW_CODE"))
        #expect(RoutePresentation.assessment(future).text == "Other condition (NEW_CODE)")
    }

    @Test func constraintsLine() {
        let line = RoutePresentation.constraintsLine([
            RouteAppliedConstraint(factor: .steps, requirementID: .r01, importance: .critical, limit: 0, unit: .count),
            RouteAppliedConstraint(factor: .clearWidth, requirementID: RequirementID("R09"), importance: .critical, limit: 80, unit: .cm),
        ])
        #expect(line == "Using: step-free, clear width 80 cm — your settings")
        #expect(RoutePresentation.constraintsLine([]) == "Your profile has no route settings — only closures and unknown links are checked.")
    }

    @Test func blockedPathIsNeverRenderedAsInstructions() {
        // Even if a route were (wrongly) present, no_compatible_route gives no instructions.
        let result = Sample.result(.noCompatibleRoute, route: Sample.stairsPlan, blockers: [Sample.stairsBlocker],
                                   blockedPath: [Sample.a, Sample.b])
        #expect(RoutePresentation.instructionSteps(result, graph: Sample.graph).isEmpty)
        #expect(RoutePresentation.alternativeSteps(result, graph: Sample.graph) == nil)
        #expect(RoutePresentation.blockedPathNames(result, graph: Sample.graph) == ["Upper stairs", "Lower entrance"])
        #expect(RoutePresentation.blockerSentences(result, graph: Sample.graph)
            == ["Stairs between Upper stairs and Lower entrance — you need step-free access."])
        // Not connected: nothing to follow either.
        #expect(RoutePresentation.instructionSteps(Sample.result(.notConnected), graph: Sample.graph).isEmpty)
        // A blocked path on any other status is not shown.
        #expect(RoutePresentation.blockedPathNames(Sample.result(.notConnected, blockedPath: [Sample.a]), graph: Sample.graph).isEmpty)
    }

    @Test func stepsCarryInstructionFloorAndPhoto() {
        let result = Sample.result(.routeWithUnknowns, route: Sample.stairsPlan)
        let steps = RoutePresentation.instructionSteps(result, graph: Sample.graph)
        #expect(steps.map(\.instruction) == ["Start at Upper stairs", "Take the stairs to Lower entrance"])
        #expect(steps[0].tourStop != nil && steps[1].tourStop == nil)
        #expect(steps[1].floorLabel == "-1")
        #expect(steps[1].assessments.first?.style == .mismatch)
        #expect(RoutePresentation.instruction(mode: .elevator, to: "Lift (-1)", lengthM: nil) == "Take the elevator to Lift (-1)")
        // A length only appears when one was recorded.
        #expect(RoutePresentation.instruction(mode: .walkway, to: "Hall", lengthM: 12).contains("12 m recorded length"))
    }

    @Test func staleIsNotResolved() {
        #expect(RoutePresentation.stateText(.stale) == "Needs recheck — status unknown")
        #expect(RoutePresentation.stateText(.stale) != RoutePresentation.stateText(.resolved))
        #expect(!RoutePresentation.stateText(.stale).lowercased().contains("resolved"))
        #expect(RoutePresentation.stateText(.reported) == "Unconfirmed report")
        #expect(BarrierReportState.stale.isOpen)
        #expect(!BarrierReportState.resolved.isOpen)
    }

    @Test func reportLocation() {
        let atCheckpoint = BarrierReport(id: UUID(), placeID: Sample.place, checkpointID: Sample.a, category: .closedDoor, state: .reported,
                                         isTest: true, reportedAt: .now, recheckAfter: .now)
        #expect(RoutePresentation.location(atCheckpoint, graph: Sample.graph) == "At Upper stairs")
        var onEdge = atCheckpoint
        onEdge.checkpointID = nil
        onEdge.connectionID = Sample.edge
        #expect(RoutePresentation.location(onEdge, graph: Sample.graph) == "Between Upper stairs and Lower entrance")
        onEdge.connectionID = UUID()
        #expect(RoutePresentation.location(onEdge, graph: Sample.graph) == "Location not in the current map")
    }

    @Test func turkishCatalogIsComplete() {
        // Separate bundle lookups so the shared English setting of the other tests is untouched.
        let tr = try! #require(Bundle.module(routeLanguage: "tr"))
        func t(_ key: String) -> String { tr.localizedString(forKey: key, value: nil, table: nil) }
        #expect(t("Route with verified conditions for your needs") == "İhtiyaçlarınız için koşulları doğrulanmış rota")
        #expect(t("Needs recheck — status unknown") == "Yeniden kontrol gerekli — durum bilinmiyor")
        #expect(t("Prototype guidance from mapped data. Not a safety guarantee — check conditions on site.") != "Prototype guidance from mapped data. Not a safety guarantee — check conditions on site.")
        #expect(t("Test report") == "Test bildirimi")
    }

    @Test func englishPlurals() {
        #expect(RouteText.checkpointCount(1) == "1 checkpoint")
        #expect(RouteText.checkpointCount(12) == "12 checkpoints")
        #expect(RouteText.currentConditions(0) == "Current conditions: no reports")
        #expect(RouteText.currentConditions(1) == "Current conditions: 1 report")
    }

    @Test func floorGroupsUpperFirstAndNoFloorLast() {
        var graph = FixtureIndoor.graph
        graph.nodes.append(IndoorNode(id: UUID(), type: .other, name: "FX Nowhere"))
        #expect(graph.floorGroups.map(\.level) == [1, 0, -1, nil])
    }
}

struct RouteNavigationTests {
    init() { english() }

    static let steps: [StepDisplay] = (1...3).map { position in
        StepDisplay(position: position, checkpointID: UUID(), name: "P\(position)", floorLabel: nil,
                    mode: position == 1 ? nil : .elevator, connectionID: position == 1 ? nil : UUID(),
                    instruction: position == 1 ? "Start at P1" : "Take the elevator to P\(position)", assessments: [], tourStop: nil)
    }

    @Test func advanceAndArrive() {
        var nav = RouteNavigation(steps: Self.steps)
        #expect(nav.phase == .locating)
        #expect(nav.defaultStartID == Self.steps[0].checkpointID)
        do { let ok = nav.advance(); #expect(!ok) }
        do { let ok = nav.begin(at: Self.steps[0].checkpointID); #expect(ok) }
        #expect(nav.phase == .guiding)
        #expect(nav.nextInstruction == "Next: Take the elevator to P2")
        do { let ok = nav.advance(); #expect(ok) }
        #expect(nav.current?.name == "P2")
        do { let ok = nav.advance(); #expect(ok) }
        #expect(nav.phase == .arrived)
        do { let ok = nav.advance(); #expect(!ok) }
    }

    @Test func pauseBlocksAdvance() {
        var nav = RouteNavigation(steps: Self.steps)
        nav.begin(at: Self.steps[0].checkpointID)
        nav.pause()
        #expect(nav.isPaused)
        do { let ok = nav.advance(); #expect(!ok) }
        nav.resume()
        do { let ok = nav.advance(); #expect(ok) }
    }

    @Test func notSureReturnsToPickerAndResetGoesToStart() {
        var nav = RouteNavigation(steps: Self.steps)
        nav.begin(at: Self.steps[1].checkpointID)
        #expect(nav.index == 1)
        nav.relocate()
        #expect(nav.phase == .locating)
        do { let ok = nav.advance(); #expect(!ok) }
        nav.reset()
        #expect(nav.index == 0 && nav.phase == .locating)
        // A checkpoint that is not on the route is refused (the caller offers to re-plan).
        do { let ok = nav.begin(at: UUID()); #expect(!ok) }
        #expect(nav.phase == .locating)
        // Starting at the destination means arrived.
        do { let ok = nav.begin(at: Self.steps[2].checkpointID); #expect(ok) }
        #expect(nav.phase == .arrived)
    }
}

@MainActor
struct RouteFlowModelTests {
    init() { english() }

    @Test func noPublishedGraphHidesEntry() async {
        let model = RouteFlowModel(placeID: UUID(), service: FakeIndoorService())
        await model.load()
        #expect(model.graphState == .unavailable)
    }

    @Test func loadsGraphReportsAndDefaultStart() async {
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService())
        await model.load()
        #expect(model.graph?.isFixture == true)
        #expect(model.fromID == FixtureIndoor.entranceID) // primary entrance
        #expect(model.openReportCount == 2)
        #expect(RouteText.coverage(model.graph!.coverage) == "8 checkpoints · 7 connections · schematic")
    }

    @Test func stepFreeProfileUsesTheLift() async {
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService())
        await model.load()
        model.toID = FixtureIndoor.restroomID
        #expect(await model.plan(profile: Profiles.stepFree))
        let result = try! #require(model.result)
        #expect(result.status == .verifiedRoute)
        let modes = model.instructionSteps.compactMap(\.mode)
        #expect(modes.contains(.elevator))
        #expect(!modes.contains(.stairs))
        #expect(result.alternative == nil)
        #expect(model.plannedProfileName == "Me")
    }

    @Test func alternativeIsKeptSeparate() async {
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService())
        await model.load()
        model.fromID = FixtureIndoor.lobbyID
        model.toID = FixtureIndoor.lowerCorridorID
        #expect(await model.plan(profile: Profiles.fewSteps))
        let result = try! #require(model.result)
        #expect(result.status == .verifiedRoute)
        let route = RoutePresentation.instructionSteps(result, graph: model.graph)
        let alternative = try! #require(RoutePresentation.alternativeSteps(result, graph: model.graph))
        #expect(route.compactMap(\.mode).contains(.elevator))
        #expect(!route.compactMap(\.mode).contains(.stairs))
        #expect(alternative.compactMap(\.mode) == [.stairs])
        #expect(alternative.count < route.count)
        #expect(alternative.flatMap(\.assessments).contains { $0.style == .notVerified })
    }

    @Test func noCompatibleRouteAndNotConnected() async {
        let service = FakeIndoorService(graphs: [Sample.graph], reports: [])
        let model = RouteFlowModel(placeID: Sample.place, service: service)
        await model.load()
        model.fromID = Sample.a
        model.toID = Sample.b
        #expect(await model.plan(profile: Profiles.stepFree))
        #expect(model.result?.status == .noCompatibleRoute)
        #expect(model.result?.blockedPath == [Sample.a, Sample.b])
        #expect(model.instructionSteps.isEmpty)

        let fixture = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService())
        await fixture.load()
        fixture.toID = FixtureIndoor.terraceID
        await fixture.plan(profile: nil)
        #expect(fixture.result?.status == .notConnected)
        fixture.toID = FixtureIndoor.entranceID
        await fixture.plan(profile: nil)
        #expect(fixture.result?.status == .sameCheckpoint)
    }

    @Test func pollingDetectsRevisionChangeAndReplanClearsIt() async {
        let service = FakeIndoorService()
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: service)
        await model.load()
        model.toID = FixtureIndoor.restroomID
        await model.plan(profile: Profiles.stepFree)
        #expect(!model.conditionsChanged)
        #expect(await model.refreshReports() == false) // nothing changed

        let outage = BarrierReport(id: UUID(), placeID: FixtureIndoor.placeID, connectionID: FixtureIndoor.liftEdgeID,
                                   category: .elevatorOutOfService, state: .confirmed, isTest: true, reportedAt: .now, recheckAfter: .now)
        await service.replaceReports(placeID: FixtureIndoor.placeID, [outage])
        #expect(await model.refreshReports())
        #expect(model.conditionsChanged)

        #expect(await model.replan())
        #expect(!model.conditionsChanged)
        // The confirmed lift outage closes the step-free way.
        #expect(model.result?.status == .noCompatibleRoute)
    }

    @Test func pollLoopRefreshesUntilCancelled() async throws {
        let service = FakeIndoorService()
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: service)
        await model.load()
        let before = await service.reportRequests
        let task = Task { await model.pollReports(every: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(150))
        task.cancel()
        _ = await task.value
        let after = await service.reportRequests
        #expect(after - before >= 2)
    }

    @Test func submitAndReview() async throws {
        let service = FakeIndoorService(role: .contributor)
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: service)
        await model.load()
        #expect(model.isContributor)
        let created = try await model.submit(NewBarrierReport(target: .checkpoint(FixtureIndoor.lobbyID), category: .blockedPath,
                                                              note: "  boxes  ", isTest: true))
        #expect(!created.duplicate)
        #expect(created.report.isTest && created.report.state == .reported && created.report.note == "boxes")
        #expect(model.openReportCount == 3)
        let again = try await model.submit(NewBarrierReport(target: .checkpoint(FixtureIndoor.lobbyID), category: .blockedPath, isTest: true))
        #expect(again.duplicate && again.report.corroborations == 1)
        let resolved = try await model.review(created.report.id, action: .resolve)
        #expect(resolved.state == .resolved)
        #expect(model.openReportCount == 2)
    }

    @Test func viewersCannotReview() async {
        let model = RouteFlowModel(placeID: FixtureIndoor.placeID, service: FakeIndoorService(role: .viewer))
        await model.load()
        #expect(!model.isContributor)
        await #expect(throws: DomainError.server(code: "forbidden", retryable: false, requestId: nil)) {
            _ = try await model.review(FixtureIndoor.reports()[0].id, action: .confirm)
        }
    }
}
