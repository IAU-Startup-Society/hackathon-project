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
        c.setProfile(ProfileTemplate.template(.cane).makeBody(), name: "Dad")
        #expect(c.needs.profileName == "Dad" && !c.needs.stepFreeRequired)
        c.setOverride(.manualWheelchair)
        #expect(c.needs.stepFreeRequired)
        c.setOverride(nil)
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
