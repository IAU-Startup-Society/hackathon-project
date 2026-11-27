import Domain
import Foundation
@testable import LensFeature
@testable import SpatialKit
import Testing

/// Live 2.0 controller on the Simulator (no ARKit): honest unavailable status, separate live-cloud consent, needs.
@MainActor
@Suite("Live 2.0 — Lens controller")
struct LiveLensControllerTests {
    func make(_ defaults: UserDefaults) -> LiveLensController {
        let pipeline = LiveVisionPipeline(controller: ARSessionController(tier: .photoOnly), engine: nil)
        return LiveLensController(pipeline: pipeline, lens: FakeLensService(), defaults: defaults)
    }

    func freshDefaults() -> UserDefaults {
        let name = "live-tests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func withoutARTheStatusSaysUnavailableNotLive() {
        let c = make(freshDefaults())
        c.start(cloudConsentAllowed: true)
        #expect(c.status == .unavailable(.noAR))
        c.stop()
    }

    @Test func liveCloudNeedsItsOwnOptInEvenWithBaseConsent() {
        let d = freshDefaults()
        let c = make(d)
        c.start(cloudConsentAllowed: true)
        #expect(c.liveCloudConsent == .undecided)
        #expect(c.cloud == .off)
        #expect(c.shouldOfferCloud)
        c.decideLiveCloud(allow: true)
        #expect(c.cloud == .idle)
        c.setBaseConsent(false) // turning off cloud analysis in Lens turns live cloud off too
        #expect(c.cloud == .off)
        #expect(make(d).liveCloudConsent == .allowed) // remembered
        c.stop()
    }

    @Test func pauseAndResume() {
        let c = make(freshDefaults())
        c.start(cloudConsentAllowed: false)
        c.pause()
        #expect(c.status == .paused && c.isPaused)
        c.resume()
        #expect(!c.isPaused)
        c.stop()
    }

    @Test func profileAndOverrideDriveTheNeeds() {
        let c = make(freshDefaults())
        // Path first: no profile → wheelchair default (labelled default), step-free required.
        #expect(c.usesWheelchairDefault && c.needs.stepFreeRequired && c.needs.profileName != nil)
        c.setProfile(ProfileTemplate.template(.cane).makeBody(), name: "Dad")
        // The chip shows the readable template name, not the profile's own name.
        let caneLabel = c.needs.profileName
        #expect(caneLabel != nil && caneLabel != "Dad" && !c.needs.stepFreeRequired && !c.usesWheelchairDefault)
        c.setOverride(.manualWheelchair)
        #expect(c.needs.stepFreeRequired)
        c.setOverride(nil)
        #expect(c.needs.profileName == caneLabel)
        // A custom profile keeps its own name.
        var custom = ProfileTemplate.template(.cane).makeBody()
        custom.templateKey = ProfileTemplateKey.custom.rawValue
        c.setProfile(custom, name: "Dad")
        #expect(c.needs.profileName == "Dad")
    }

    @Test func wireLabelsAreSafeForTheContract() {
        #expect(LiveLensController.wireLabel("Floor (Other)") == "floor (other)")
        #expect(LiveLensController.wireLabel("ü\"; DROP") == " drop")
        #expect(LiveLensController.wireLabel("€€") == "unknown")
    }

    @Test func fakeServiceReturnsALabelledDemoResult() async throws {
        let r = try await FakeLensService().analyzeLive(LiveFrameUpload(
            frameId: UUID(), capturedAt: .now, jpeg: Data(), width: 10, height: 10, needs: [],
            localDetections: [LiveLocalDetection(trackRef: "t4", localLabel: "chair", box: [0.1, 0.2, 0.3, 0.4], inEstimatedPath: true)]
        ))
        #expect(r.isFixture && r.observations.first?.trackRef == "t4")
    }
}

@MainActor
@Suite("Live 2.0 — cloud reliability")
struct LiveCloudReliabilityTests {
    @Test func failuresMapToHonestStatesAndBackoff() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(LiveLensController.cloudFailure(DomainError.offline, now: now).0 == .offline)
        let (rl, wait, kind) = LiveLensController.cloudFailure(DomainError.rateLimited(retryAfterSeconds: 30), now: now)
        #expect(rl == .rateLimited(until: now.addingTimeInterval(30)) && wait == 30 && kind == "rate_limited")
        let budget = LiveLensController.cloudFailure(DomainError.server(code: "analysis_budget_exceeded", retryable: false, requestId: nil), now: now)
        #expect(budget.0 == .budgetExceeded && budget.1 == 3600)
        #expect(LiveLensController.cloudFailure(LiveLensController.CloudTimeout(), now: now).2 == "timeout")
        #expect(LiveLensController.cloudFailure(DomainError.server(code: "analysis_provider_unavailable", retryable: true, requestId: nil), now: now).0 == .unavailable)
    }

    @Test func slowCallsTimeOutOnTheClient() async {
        await #expect(throws: LiveLensController.CloudTimeout.self) {
            _ = try await LiveLensController.withTimeout(.milliseconds(50)) {
                try await Task.sleep(for: .seconds(5))
                return 1
            }
        }
        let fast = try? await LiveLensController.withTimeout(.seconds(5)) { 7 }
        #expect(fast == 7)
    }
}

@MainActor
@Suite("Live 2.0 — metrics recorder")
struct LiveMetricsRecorderTests {
    @Test func showMeasurementsWritesJSONLinesWithoutImages() async throws {
        let name = "live-rec-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        let c = LiveLensController(pipeline: LiveVisionPipeline(controller: ARSessionController(tier: .photoOnly), engine: nil), lens: FakeLensService(), defaults: d)
        c.showMeasurements = true
        c.start(cloudConsentAllowed: false)
        let file = try #require(c.metricsFileName)
        try await Task.sleep(for: .milliseconds(1200))
        c.stop()
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("LiveMetrics")
        let text = try String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
        let first = try #require(text.split(separator: "\n").first)
        let row = try #require(try JSONSerialization.jsonObject(with: Data(first.utf8)) as? [String: Any])
        #expect(row["cameraFPS"] != nil && row["thermal"] != nil && row["memoryMB"] != nil && row["cloudCalls"] != nil)
        #expect(!text.contains("jpeg") && !text.contains("base64"))
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(file))
        d.removePersistentDomain(forName: name)
    }
}
