import Domain
import Foundation
import Testing
@testable import CaptureFeature

@MainActor
struct CaptureFlowModelTests {
    static let realPlace = PlaceDetail(
        id: UUID(uuidString: "53a2e98a-904e-8936-8ce6-27fb669542fa")!, name: "Test Building (real)", category: .education,
        location: Coordinate(lat: 40.989583, lon: 28.796667),
        floors: [Floor(id: UUID(), levelIndex: 0, label: "Ground floor")],
        checkpoints: [], isFixture: false
    )
    static let nearFix = LocationFix(coordinate: Coordinate(lat: 40.98965, lon: 28.79670), accuracyM: 14)

    /// A scan whose fixture suggestions are reviewed: stairs confirmed, door left as a suggestion.
    func makeScan(_ lens: FakeLensService) async throws -> UUID {
        let scan = try await lens.createScan(NewScan(deviceTier: .ar, appVersion: "0.2.0"))
        let frame = FrameUpload(jpeg: Data([0xFF, 0xD8]), meta: FrameMetadata(clientFrameId: UUID(), capturedAt: .now, orientation: "up", imageWidth: 10, imageHeight: 10))
        let result = try await lens.analyze(scanId: scan.id, frame: frame)
        let stairs = try #require(result.findings.first { $0.featureType == .stairs })
        _ = try await lens.review(findingId: stairs.id, .confirm)
        return scan.id
    }

    func makeModel(
        lens: FakeLensService, capture: FakeCaptureService, location: LocationResult = .fix(nearFix), scanId: UUID
    ) -> CaptureFlowModel {
        CaptureFlowModel(draft: CaptureDraft(scanId: scanId), capture: capture, lens: lens, location: FakeLocationProvider(location))
    }

    @Test func nearbyPlacesUseA150mLongitudeFirstBox() async throws {
        let lens = FakeLensService()
        let capture = FakeCaptureService(places: [Self.realPlace] + FixtureData.details)
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        #expect(model.nearby.map(\.id) == [Self.realPlace.id])
        let box = try #require(await capture.requestedAreas.first)
        #expect(box.minLon < 28.79670 && 28.79670 < box.maxLon)
        #expect(box.minLat < 40.98965 && 40.98965 < box.maxLat)
        let widthM = GeoMath.distanceMeters(Coordinate(lat: 40.98965, lon: box.minLon), Coordinate(lat: 40.98965, lon: box.maxLon))
        #expect(abs(widthM - 300) < 5)
        #expect(box.queryValue.hasPrefix("28.79")) // longitude first
    }

    @Test func guestPublishEndsSavedPrivately() async throws {
        let lens = FakeLensService(role: .viewer)
        let capture = FakeCaptureService(places: [Self.realPlace] + FixtureData.details)
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        #expect(!model.isContributor)
        await model.choosePlace(id: Self.realPlace.id)
        #expect(model.path == [.checkpoint])
        model.attestation = PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)
        #expect(model.publishable.count == 1)
        #expect(model.unreviewed.count == 2)
        await model.publish()
        #expect(model.outcome == .savedPrivately)
        #expect(model.needsInvite)
        #expect(model.path.last == .done)
    }

    @Test func fixtureResultsAreNotPublishedToARealPlace() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor, places: [Self.realPlace])
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        await model.choosePlace(id: Self.realPlace.id)
        #expect(model.hasFixtureFindings)
        #expect(!model.canPublish) // attestations missing
        model.attestation = PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)
        await model.publish()
        guard case .published(let result) = model.outcome else { Issue.record("expected a publish result"); return }
        #expect(result.published.isEmpty)
        #expect(result.skipped.map(\.code) == [.fixtureData])
        #expect(["Recorded demo results can't be published to a real place.", "Kayıtlı demo sonuçları gerçek bir yere yayımlanamaz."].contains(CaptureText.skipReason(.fixtureData)))
        let request = try #require(await lens.publishRequests.first)
        #expect(request.placeId == Self.realPlace.id)
        #expect(request.attestation.isComplete)
        #expect(request.observationIds.count == 1) // unconfirmed suggestions are never sent
    }

    @Test func evidencePhotosAreOptIn() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor, places: [Self.realPlace])
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        await model.choosePlace(id: Self.realPlace.id)
        await model.loadScan()
        #expect(model.includedMediaIds.isEmpty) // no photo becomes public unless the contributor ticks it
        model.attestation = PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)
        await model.publish()
        let request = try #require(await lens.publishRequests.first)
        #expect(request.mediaIds.isEmpty)
    }

    @Test func fixtureResultsPublishToTheFixturePlace() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor)
        let model = makeModel(lens: lens, capture: capture, location: .fix(LocationFix(coordinate: Coordinate(lat: 0.0005, lon: 0.0005), accuracyM: 10)), scanId: try await makeScan(lens))
        await model.start()
        await model.choosePlace(id: FixtureData.fixturePlaceID)
        let entrance = try #require(model.place?.checkpoints.first)
        model.chooseCheckpoint(entrance)
        #expect(model.path == [.checkpoint, .stepFree])
        await model.answerStepFree(.notSure)
        #expect(await lens.manualFindings.isEmpty) // "Not sure" sends nothing
        model.attestation = PublishAttestation(hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true)
        await model.publish()
        guard case .published(let result) = model.outcome else { Issue.record("expected a publish result"); return }
        #expect(result.published.count == 1)
    }

    @Test func duplicateCandidatesThenCreateNew() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor, places: [Self.realPlace])
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        model.beginAddPlace()
        #expect(model.path == [.addPlace])
        #expect(model.pin == Self.nearFix.coordinate)
        #expect(model.pinSource == .gpsCapture)
        #expect(!model.canCreatePlace) // no name yet
        model.newPlaceName = "T Blok side wing"
        model.linkApplePlace(id: "I1234", displayName: "Some Apple name")
        await model.createPlace()
        #expect(model.duplicates?.map(\.id) == [Self.realPlace.id])
        await model.createPlace(confirmNotDuplicate: true)
        #expect(model.duplicates == nil)
        #expect(model.place?.name == "T Blok side wing")
        #expect(model.path == [.checkpoint])
        let sent = await capture.createdPlaces
        #expect(sent.count == 2)
        #expect(sent.last?.confirmNotDuplicate == true)
        #expect(sent.last?.applePlaceID == "I1234")
        #expect(sent.last?.accuracyM == 14)
    }

    @Test func choosingADuplicateUsesThatPlace() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor, places: [Self.realPlace])
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        model.beginAddPlace()
        model.newPlaceName = "T Blok"
        await model.createPlace()
        let candidate = try #require(model.duplicates?.first)
        await model.choosePlace(id: candidate.id)
        #expect(model.place?.id == Self.realPlace.id)
        #expect(model.path == [.checkpoint])
    }

    @Test func draggingThePinSwitchesToMapPin() async throws {
        let lens = FakeLensService()
        let model = makeModel(lens: lens, capture: FakeCaptureService(places: []), scanId: try await makeScan(lens))
        await model.start()
        model.beginAddPlace()
        model.movePin(to: Self.nearFix.coordinate) // map settling on the same spot is not a drag
        #expect(model.pinSource == .gpsCapture)
        model.nudgePin(northMeters: 5, eastMeters: 0)
        #expect(model.pinSource == .mapPin)
        let moved = GeoMath.distanceMeters(Self.nearFix.coordinate, try #require(model.pin))
        #expect(abs(moved - 5) < 0.5)
        model.resetPinToFix()
        #expect(model.pinSource == .gpsCapture)
    }

    @Test func locationDeniedFallsBackToTheMap() async throws {
        let lens = FakeLensService()
        let capture = FakeCaptureService(places: [Self.realPlace])
        let model = makeModel(lens: lens, capture: capture, location: .denied, scanId: try await makeScan(lens))
        await model.start()
        #expect(model.location == .denied)
        await model.useMapSpot(Coordinate(lat: 40.9896, lon: 28.7967))
        #expect(model.fix?.accuracyM == nil)
        #expect(model.nearby.count == 1)
        model.beginAddPlace()
        #expect(model.pinSource == .mapPin)
    }

    @Test func guestCannotAddAPlaceAndGetsTheInviteOffer() async throws {
        let lens = FakeLensService()
        let capture = FakeCaptureService(places: [])
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        model.beginAddPlace()
        model.newPlaceName = "New place"
        await model.createPlace()
        #expect(model.needsInvite)
        #expect(model.place == nil)
        let wrong = await model.redeemInvite(code: "WRONG", handle: "ayse-k")
        #expect(["This invite code isn't valid.", "Bu davet kodu geçerli değil."].contains(wrong ?? ""))
        #expect(await model.redeemInvite(code: "DEMO-INVITE", handle: "ayse-k") == nil)
        #expect(model.isContributor)
        await model.createPlace()
        #expect(model.place?.name == "New place")
    }

    @Test func stepFreeAnswerCreatesAnEntranceObservationWhenThereIsNone() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor)
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        await model.choosePlace(id: FixtureData.fixturePlaceID)
        model.chooseCheckpoint(try #require(model.place?.checkpoints.first))
        await model.answerStepFree(.yes(.ramp))
        let manual = try #require(await lens.manualFindings.first)
        #expect(manual.featureType == .entrance)
        #expect(manual.attributes.stepFreeRoute == .yes)
        #expect(manual.attributes.via == .ramp)
        #expect(manual.checkpointId == model.checkpoint?.id)
        #expect(model.path.last == .publish)
        #expect(model.publishable.contains { $0.featureType == .entrance })
    }

    @Test func stepFreeAnswerCorrectsAnExistingEntranceSuggestion() async throws {
        let lens = FakeLensService(role: .contributor)
        let scan = try await lens.createScan(NewScan(deviceTier: .ar, appVersion: "0.2.0"))
        var result = LensFixtures.entranceAnalysis()
        result.findings.append(Finding(id: UUID(), featureType: .entrance, origin: .aiSuggested, reviewState: .suggested, isFixture: true))
        await lens.setAnalyzeBehavior(.succeed(result))
        _ = try await lens.analyze(scanId: scan.id, frame: FrameUpload(jpeg: Data(), meta: FrameMetadata(clientFrameId: UUID(), capturedAt: .now, orientation: "up", imageWidth: 1, imageHeight: 1)))
        let model = makeModel(lens: lens, capture: FakeCaptureService(user: LensFixtures.demoContributor), scanId: scan.id)
        await model.start()
        await model.choosePlace(id: FixtureData.fixturePlaceID)
        model.chooseCheckpoint(try #require(model.place?.checkpoints.first))
        await model.answerStepFree(.no)
        let review = try #require(await lens.reviews.last)
        #expect(review.1.action == .correct)
        #expect(review.1.attributes?.stepFreeRoute == StepFreeRoute.no)
        #expect(review.1.checkpointId == model.checkpoint?.id)
        #expect(await lens.manualFindings.isEmpty)
    }

    @Test func checkpointCreationUnavailableIsGraceful() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor, checkpoints: .unavailable)
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        await model.choosePlace(id: FixtureData.fixturePlaceID)
        let ok = await model.createCheckpoint(NewCheckpoint(type: .entrance, name: "Side entrance", floorLevelIndex: 0))
        #expect(!ok)
        #expect(model.checkpointCreationUnavailable)
        #expect(["Can't create checkpoints yet. Choose an existing one.", "Henüz kontrol noktası oluşturulamıyor. Var olan birini seçin."].contains(model.formError ?? ""))
    }

    @Test func newCheckpointIsChosenAndEntranceAsksTheQuestion() async throws {
        let lens = FakeLensService(role: .contributor)
        let capture = FakeCaptureService(user: LensFixtures.demoContributor)
        let model = makeModel(lens: lens, capture: capture, scanId: try await makeScan(lens))
        await model.start()
        await model.choosePlace(id: FixtureData.fixturePlaceID)
        #expect(await model.createCheckpoint(NewCheckpoint(type: .entrance, name: "Side entrance", floorLevelIndex: 1, floorLabel: "First floor")))
        #expect(model.checkpoint?.name == "Side entrance")
        #expect(model.path.last == .stepFree)
        #expect(model.place?.checkpoints.count == 2)
        #expect(await capture.createdCheckpoints.first?.location == Self.nearFix)
    }
}
