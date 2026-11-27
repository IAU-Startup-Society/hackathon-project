import Domain
import Foundation
import Testing
@testable import CaptureFeature

/// P05-T02: the Done screen offers "View place" only when something was published to the place.
@MainActor
struct ViewPlaceLinkTests {
    let base = CaptureFlowModelTests()
    let attested = PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)

    @Test func publishedFindingsOfferThePlace() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor)
        let model = base.makeModel(
            lens: lens, capture: capture,
            location: .fix(LocationFix(coordinate: Coordinate(lat: 0.0005, lon: 0.0005), accuracyM: 10)),
            scanId: try await base.makeScan(lens)
        )
        await model.start()
        await model.choosePlace(id: FixtureData.fixturePlaceID)
        #expect(model.publishedPlaceID == nil) // nothing published yet
        model.attestation = attested
        await model.publish()
        #expect(model.publishedPlaceID == FixtureData.fixturePlaceID)
    }

    @Test func savedPrivatelyOffersNoPlace() async throws {
        let lens = FakeLensService(role: .viewer)
        let capture = FakeCaptureService(places: [CaptureFlowModelTests.realPlace] + FixtureData.details)
        let model = base.makeModel(lens: lens, capture: capture, scanId: try await base.makeScan(lens))
        await model.start()
        await model.choosePlace(id: CaptureFlowModelTests.realPlace.id)
        model.attestation = attested
        await model.publish()
        #expect(model.outcome == .savedPrivately)
        #expect(model.publishedPlaceID == nil)
    }

    @Test func allSkippedOffersNoPlace() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor, places: [CaptureFlowModelTests.realPlace])
        let model = base.makeModel(lens: lens, capture: capture, scanId: try await base.makeScan(lens))
        await model.start()
        await model.choosePlace(id: CaptureFlowModelTests.realPlace.id)
        model.attestation = attested
        await model.publish() // fixture findings are skipped at a real place
        guard case .published(let result) = model.outcome else { Issue.record("expected a publish result"); return }
        #expect(result.published.isEmpty)
        #expect(model.publishedPlaceID == nil)
    }
}
