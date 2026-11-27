import CoreGraphics
import Domain
import Foundation
import ImageIO
import simd
import SpatialKit
import Testing
import UniformTypeIdentifiers
@testable import LensFeature

@MainActor
final class FakeCamera: LensCamera {
    var supportsAnchoring: Bool
    var deviceTier: CaptureDeviceTier
    var arSessionId: UUID? = UUID()
    var trackingState: TrackingStateCode = .normal
    var isMovingTooFast = false
    var started = 0
    var left = 0
    var removed: [UUID] = []
    var discarded: [UUID] = []
    var captureError: (any Error)?
    /// Feature types that the automatic resolver places; everything else is "not placed".
    var autoPlaced: Set<String> = ["stairs"]
    var centreHits = true

    init(anchoring: Bool = true) {
        supportsAnchoring = anchoring
        deviceTier = anchoring ? .ar : .photoOnly
    }

    func start() { started += 1 }
    func leave() { left += 1 }

    func captureKeyframe() async throws -> CapturedFrame {
        if let captureError { throw captureError }
        let id = UUID()
        let meta = FrameMetadata(clientFrameId: id, capturedAt: .now, orientation: "right", imageWidth: 1152, imageHeight: 1536, trackingState: "normal")
        return CapturedFrame(upload: FrameUpload(jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]), meta: meta), keyframeId: id)
    }

    private func placed(_ id: UUID, _ method: PlacementMethod) -> FindingPlacement {
        .placed(
            AnchorRecord(observationId: id, arSessionId: arSessionId!, transform: matrix_identity_float4x4, placementMethod: method, trackingState: .normal),
            .added(markerId: UUID())
        )
    }

    func place(findingId: UUID, featureType: String, bbox: [Double], keyframeId: UUID) async -> FindingPlacement {
        autoPlaced.contains(featureType) ? placed(findingId, .autoRaycast) : .notPlaced(.tooFewHits)
    }

    func placeAtCentre(findingId: UUID, featureType: String) -> FindingPlacement {
        centreHits ? placed(findingId, .userTap) : .notPlaced(.noSurfaceHit)
    }

    func placeByTap(findingId: UUID, featureType: String, at point: CGPoint) -> FindingPlacement {
        placed(findingId, .userTap)
    }

    func remove(findingId: UUID) { removed.append(findingId) }
    func discardKeyframe(_ keyframeId: UUID) async { discarded.append(keyframeId) }
}

@MainActor
struct LensModelTests {
    let store = InMemoryConsentStore(allowedProviderId: "fixture", safetyCardSeen: true)

    func makeModel(
        _ service: FakeLensService = FakeLensService(),
        camera: FakeCamera = FakeCamera(),
        store: InMemoryConsentStore? = nil,
        announcements: AnnouncementLog = AnnouncementLog()
    ) -> LensModel {
        LensModel(lens: service, camera: camera, consentStore: store ?? self.store, appVersion: "0.2.0", announce: { announcements.append($0) })
    }

    // MARK: Consent (T08)

    @Test func firstUseShowsSafetyCardThenConsentNamingTheProvider() async {
        let store = InMemoryConsentStore()
        let camera = FakeCamera()
        let model = makeModel(FakeLensService(provider: .gemini), camera: camera, store: store)
        await model.appear()
        #expect(model.onboarding == .safety)
        #expect(camera.started == 0) // camera waits for the cards
        model.acknowledgeSafety()
        #expect(store.safetyCardSeen)
        #expect(model.onboarding == .consent(.gemini))
        let gemini = ConsentText.body(for: .gemini)
        #expect(gemini.contains("Google Gemini (an AI service)") || gemini.contains("Google Gemini (bir yapay zekâ hizmeti)"))
        model.decideConsent(allow: true)
        #expect(store.allowedProviderId == "gemini")
        #expect(model.consent == .allowed)
        #expect(camera.started == 1)
    }

    @Test func fixtureProviderWordingSaysNothingGoesToAThirdParty() {
        let text = ConsentText.body(for: .fixture)
        #expect(text.contains("Demo mode: no photo is sent to a third party; results are recorded demo results")
            || text.contains("Demo modu: hiçbir fotoğraf üçüncü bir tarafa gönderilmez; sonuçlar kayıtlı demo sonuçlarıdır"))
    }

    @Test func consentDeclinedMeansManualModeAndNoUpload() async {
        let service = FakeLensService()
        let model = makeModel(service, store: InMemoryConsentStore(safetyCardSeen: true))
        await model.appear()
        #expect(model.onboarding == .consent(.fixture))
        model.decideConsent(allow: false)
        #expect(model.isManualMode)
        #expect(!model.canAnalyze)
        model.analyze()
        await model.waitForAnalysis()
        #expect(await service.analyzeCount == 0)
        // Manual entry still works.
        let added = await model.addManual(type: .entrance, attributes: FindingAttributes(stepFreeRoute: .yes, via: .ramp))
        #expect(added?.origin == .manual)
        #expect(model.items.count == 1)
        #expect(model.items[0].placement == .notPlaced(nil))
        #expect(await service.manualFindings.first?.attributes.via == .ramp)
    }

    @Test func consentIsAskedAgainWhenTheProviderChanges() async {
        let model = makeModel(FakeLensService(provider: .gemini), store: InMemoryConsentStore(allowedProviderId: "fixture", safetyCardSeen: true))
        await model.appear()
        #expect(model.consent == .undecided)
        #expect(model.onboarding == .consent(.gemini))
    }

    // MARK: Analysis (T07/T13, 07 §5.7)

    @Test func successfulAnalysisPlacesWhatItCanAndRecordsTheAnchor() async throws {
        let service = FakeLensService()
        let camera = FakeCamera()
        let log = AnnouncementLog()
        let model = makeModel(service, camera: camera, announcements: log)
        await model.appear()
        #expect(model.canAnalyze)
        model.analyze()
        #expect(model.phase == .analyzing)
        await model.waitForAnalysis()
        #expect(model.phase == .idle)
        #expect(model.items.count == 3)
        #expect(model.lastResult?.isFixture == true)
        let stairs = model.items.first { $0.finding.featureType == .stairs }
        #expect(stairs?.placement == .placed(.autoRaycast))
        let door = model.items.first { $0.finding.featureType == .door }
        #expect(door?.placement == .notPlaced(.tooFewHits))
        let anchors = await service.anchors
        #expect(anchors.count == 1)
        #expect(anchors.first?.frameKind == "ar_session")
        #expect(anchors.first?.frameRef == camera.arSessionId?.uuidString.lowercased())
        #expect(anchors.first?.transform.count == 16)
        #expect(camera.discarded.count == 1)
        let said = try #require(log.items.last)
        #expect(said.contains("3 suggestions: stairs, handrail, door") || said.contains("3 öneri: merdiven, tırabzan, kapı"))
        #expect(said.hasPrefix("Recorded demo result.") || said.hasPrefix("Kayıtlı demo sonucu."))
        let scans = await service.createdScans
        #expect(scans.first?.deviceTier == .ar)
        #expect(scans.first?.arSessionId == camera.arSessionId)
    }

    @Test func oneRequestAtATime() async {
        let service = FakeLensService(delay: .milliseconds(200))
        let model = makeModel(service)
        await model.appear()
        model.analyze()
        model.analyze()
        await model.waitForAnalysis()
        #expect(await service.analyzeCount == 1)
    }

    @Test func timeoutOffersRetryWithTheSameKeyframe() async {
        let service = FakeLensService(analyze: .fail(.server(code: "analysis_timeout", retryable: true, requestId: nil)))
        let model = makeModel(service)
        await model.appear()
        model.analyze()
        await model.waitForAnalysis()
        #expect(model.phase == .failed(.timeout))
        #expect(LensFailure.timeout.canRetry)
        await service.setAnalyzeBehavior(.fixture)
        model.retry()
        await model.waitForAnalysis()
        #expect(model.phase == .idle)
        let uploads = await service.uploads
        #expect(uploads.count == 2)
        #expect(uploads[0].meta.clientFrameId == uploads[1].meta.clientFrameId)
    }

    @Test func budgetExceededKeepsManualEntry() async {
        let service = FakeLensService(analyze: .fail(.server(code: "analysis_budget_exceeded", retryable: false, requestId: nil)))
        let model = makeModel(service)
        await model.appear()
        model.analyze()
        await model.waitForAnalysis()
        #expect(model.phase == .failed(.budgetExceeded))
        #expect(!LensFailure.budgetExceeded.canRetry)
        #expect(await model.addManual(type: .ramp, attributes: .none) != nil)
    }

    @Test func failureCodesMapToTheirStates() {
        #expect(LensFailure(DomainError.server(code: "analysis_invalid_output", retryable: true, requestId: nil)) == .invalidOutput)
        #expect(LensFailure(DomainError.server(code: "analysis_provider_unavailable", retryable: true, requestId: nil)) == .providerUnavailable)
        #expect(LensFailure(DomainError.server(code: "analysis_in_progress", retryable: true, requestId: nil)) == .inProgress)
        #expect(LensFailure(DomainError.rateLimited(retryAfterSeconds: 12)) == .rateLimited(retryAfterSeconds: 12))
        #expect(LensFailure(DomainError.offline) == .offline)
        #expect(LensFailure(SpatialCaptureError.noFrame) == .captureFailed)
        #expect(LensFailure.rateLimited(retryAfterSeconds: 12).message.contains("12"))
    }

    @Test func leavingLensCancelsTheRequest() async {
        let service = FakeLensService(delay: .seconds(5))
        let camera = FakeCamera()
        let model = makeModel(service, camera: camera)
        await model.appear()
        model.analyze()
        try? await Task.sleep(for: .milliseconds(50))
        model.disappear()
        #expect(model.phase == .idle)
        #expect(camera.left == 1)
        await model.waitForAnalysis()
        #expect(model.items.isEmpty)
        #expect(model.phase == .idle)
    }

    @Test func movingTooFastDisablesAnalyze() async {
        let camera = FakeCamera()
        let model = makeModel(camera: camera)
        await model.appear()
        camera.isMovingTooFast = true
        #expect(model.isMovingTooFast)
        #expect(!model.canAnalyze)
    }

    // MARK: Placement (T13)

    @Test func notPlacedFindingCanBePlacedAtCentre() async {
        let service = FakeLensService()
        let model = makeModel(service)
        await model.appear()
        model.analyze()
        await model.waitForAnalysis()
        let door = try! #require(model.items.first { $0.finding.featureType == .door })
        model.beginPlacing(door.id)
        #expect(model.placingFindingID == door.id)
        await model.placeAtCentre(door.id)
        #expect(model.item(door.id)?.placement == .placed(.userTap))
        #expect(model.placingFindingID == nil)
        let anchors = await service.anchors
        #expect(anchors.map(\.placementMethod).contains(.userTap))
    }

    @Test func missedCentreKeepsNotPlaced() async {
        let camera = FakeCamera()
        camera.centreHits = false
        let model = makeModel(camera: camera)
        await model.appear()
        model.analyze()
        await model.waitForAnalysis()
        let door = try! #require(model.items.first { $0.finding.featureType == .door })
        await model.placeAtCentre(door.id)
        #expect(model.item(door.id)?.placement == .notPlaced(.noSurfaceHit))
    }

    // MARK: Review (T12)

    @Test func confirmCorrectAndReject() async {
        let service = FakeLensService()
        let camera = FakeCamera()
        let model = makeModel(service, camera: camera)
        await model.appear()
        model.analyze()
        await model.waitForAnalysis()
        let stairs = try! #require(model.items.first { $0.finding.featureType == .stairs })
        let door = try! #require(model.items.first { $0.finding.featureType == .door })
        let handrail = try! #require(model.items.first { $0.finding.featureType == .handrail })

        #expect(await model.confirm(stairs.id))
        #expect(model.item(stairs.id)?.finding.reviewState == .confirmed)
        #expect(model.item(stairs.id)?.finding.isFixture == true)

        var attrs = door.finding.attributes
        attrs.doorOperation = .automaticSliding
        #expect(await model.save(door.id, type: .door, attributes: attrs))
        #expect(model.item(door.id)?.finding.reviewState == .corrected)
        #expect(model.item(door.id)?.finding.attributes.doorOperation == .automaticSliding)

        #expect(await model.reject(handrail.id))
        #expect(camera.removed == [handrail.id])
        #expect(!model.visibleItems.contains { $0.id == handrail.id })

        let reviews = await service.reviews
        #expect(reviews.map(\.1.action) == [.confirm, .correct, .reject])
        #expect(model.confirmedUnpublished.count == 2)
        #expect(model.captureDraft()?.evidenceImages.count == 1)
    }

    @Test func confirmWithEditsIsSentAsCorrection() async {
        let service = FakeLensService()
        let model = makeModel(service)
        await model.appear()
        model.analyze()
        await model.waitForAnalysis()
        let stairs = try! #require(model.items.first { $0.finding.featureType == .stairs })
        var attrs = stairs.finding.attributes
        attrs.visibleStepCount = 5
        #expect(await model.confirm(stairs.id, editedType: .stairs, editedAttributes: attrs))
        let reviews = await service.reviews
        #expect(reviews.last?.1.action == .correct)
        #expect(reviews.last?.1.attributes?.visibleStepCount == 5)
    }

    // MARK: Photo mode (T16)

    @Test func photoModeWithoutAnchors() async throws {
        let service = FakeLensService()
        let camera = FakeCamera(anchoring: false)
        let model = makeModel(service, camera: camera)
        #expect(model.mode == .photo)
        await model.appear()
        #expect(camera.started == 0)
        model.analyzePhoto(try FixtureScene.entrance.frame())
        await model.waitForAnalysis()
        #expect(model.items.count == 3)
        #expect(model.items.allSatisfy { $0.placement == .notApplicable })
        #expect(model.shownFrameId != nil)
        let scan = await service.createdScans.first
        #expect(scan?.deviceTier == .photoOnly)
        #expect(scan?.arSessionId == nil)
        let upload = try #require(await service.uploads.first)
        #expect(upload.meta.orientation == "up")
        #expect(max(upload.meta.imageWidth, upload.meta.imageHeight) <= 1536)
    }

    @Test func labelsReadLikeTheSpec() {
        let finding = LensFixtures.entranceAnalysis().findings[0]
        #expect(["Stairs · 4 visible steps · Suggestion", "Merdiven · 4 görünen basamak · Öneri"].contains(LensText.label(finding)))
    }
}

/// Collects VoiceOver announcements.
@MainActor
final class AnnouncementLog {
    var items: [String] = []
    func append(_ s: String) { items.append(s) }
}

struct PhotoFrameEncoderTests {
    /// A JPEG with EXIF (incl. GPS) and orientation 6 (rotate 90° CW).
    static func jpegWithMetadata(width: Int, height: Int) throws -> Data {
        let ctx = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(ctx.makeImage())
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        let props: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLongitude: 28.9],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "TestCam"],
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    @Test func uprightDownscaledAndWithoutMetadata() throws {
        let input = try Self.jpegWithMetadata(width: 4000, height: 3000)
        let out = try PhotoFrameEncoder.encode(imageData: input)
        // Orientation 6 makes the upright image portrait.
        #expect(out.width == 1152)
        #expect(out.height == 1536)
        let source = try #require(CGImageSourceCreateWithData(out.jpeg as CFData, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        #expect(props[kCGImagePropertyGPSDictionary] == nil)
        #expect(props[kCGImagePropertyTIFFDictionary] == nil)
        #expect(props[kCGImagePropertyExifDictionary] == nil)
        #expect(!out.jpeg.contains(Data("TestCam".utf8)))
        // No APP1 segment right after SOI/APP0.
        #expect(!out.jpeg.prefix(64).contains(Data([0xFF, 0xE1])))
    }
}
