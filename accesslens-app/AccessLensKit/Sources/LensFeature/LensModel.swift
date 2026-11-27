import CoreGraphics
import Domain
import Foundation
import Observation
import SpatialKit

/// What went wrong with an analysis, mapped from the API's problem codes (07 §5.7). Manual entry always stays
/// available; the camera never stops.
public enum LensFailure: Equatable, Sendable {
    case invalidOutput
    case providerUnavailable
    case timeout
    case budgetExceeded
    case rateLimited(retryAfterSeconds: Int?)
    case inProgress
    case offline
    case captureFailed
    case other(code: String?)

    public init(_ error: any Error) {
        if error is SpatialCaptureError || error is PhotoFrameEncoder.EncodeError {
            self = .captureFailed
            return
        }
        guard let domain = error as? DomainError else {
            self = .other(code: nil)
            return
        }
        switch domain {
        case .offline, .unreachable, .notConnected: self = .offline
        case .rateLimited(let seconds): self = .rateLimited(retryAfterSeconds: seconds)
        case .server(let code, _, _):
            switch code {
            case "analysis_invalid_output": self = .invalidOutput
            case "analysis_provider_unavailable": self = .providerUnavailable
            case "analysis_timeout": self = .timeout
            case "analysis_budget_exceeded": self = .budgetExceeded
            case "analysis_in_progress": self = .inProgress
            default: self = .other(code: code)
            }
        default: self = .other(code: domain.problemCode)
        }
    }

    public var message: String {
        switch self {
        case .invalidOutput, .providerUnavailable: L("Couldn't read the analysis. Try again or add features manually.")
        case .timeout: L("The analysis took too long. Try again, or add features manually.")
        case .budgetExceeded: L("Cloud analysis is paused for today. You can still add features manually.")
        case .rateLimited(let seconds?): L("Too many analyses in a short time. Try again in \(seconds) seconds.")
        case .rateLimited(nil): L("Too many analyses in a short time. Try again in a minute.")
        case .inProgress: L("Another analysis is still running. Wait a moment and try again.")
        case .offline: L("Can't reach AccessLens. Check your connection and try again.")
        case .captureFailed: L("Couldn't take the photo. Hold still and try again.")
        case .other: L("Something went wrong. Try again or add features manually.")
        }
    }

    public var canRetry: Bool {
        switch self {
        case .budgetExceeded: false
        default: true
        }
    }
}

/// Lens state machine (P02-T07/T08/T13/T16; 04 §5.5, 07 §5.7, 09 §3.4).
///
/// idle → analyzing (non-blocking; one request at a time) → idle with a result, or failed (manual entry still
/// available). Leaving Lens cancels the request; the server may still store the private suggestion.
@MainActor
@Observable
public final class LensModel {
    public enum Mode: Equatable, Sendable { case ar, photo }

    public enum Onboarding: Equatable, Sendable {
        case safety
        case consent(AIProvider)
    }

    public enum Phase: Equatable, Sendable {
        case idle
        case analyzing
        case failed(LensFailure)
    }

    /// Marker state of one finding.
    public enum Placement: Equatable, Sendable {
        /// Automatic placement is being tried.
        case pending
        case placed(AnchorPlacementMethod)
        /// No marker; offer **Place** and **Place at centre** (AR mode). `nil` reason: never tried (manual entry).
        case notPlaced(NotPlacedReason?)
        /// Photo mode: 2D box only, no anchors.
        case notApplicable
    }

    public struct Item: Identifiable, Equatable, Sendable {
        public var finding: Finding
        public var placement: Placement
        /// Server frame id of the evidence keyframe.
        public var frameId: UUID?
        public var markerId: UUID?
        public var id: UUID { finding.id }
    }

    public struct Evidence: Equatable, Sendable {
        public var jpeg: Data
        public var width: Int
        public var height: Int
        public var clientFrameId: UUID
        public var isFixture: Bool
    }

    public struct ResultSummary: Equatable, Sendable {
        public var frameId: UUID
        public var count: Int
        public var isFixture: Bool
        public var provider: AIProvider
        public var sceneQuality: SceneQuality
        public var notSeenInFrame: [FeatureType]
        public var notices: [AnalysisNotice]
        public var latencyMs: Int
    }

    // MARK: State

    public private(set) var mode: Mode
    public private(set) var provider: AIProvider?
    public private(set) var providerUnavailable = false
    public private(set) var onboarding: Onboarding?
    public private(set) var consent: CloudConsentDecision = .undecided
    public private(set) var phase: Phase = .idle
    public private(set) var items: [Item] = []
    public private(set) var evidence: [UUID: Evidence] = [:]
    public private(set) var lastResult: ResultSummary?
    public private(set) var scanId: UUID?
    /// Finding waiting for tap-to-place ("Tap the stairs, or press Place at centre").
    public private(set) var placingFindingID: UUID?
    /// Photo mode: the frame shown with its 2D boxes.
    public private(set) var shownFrameId: UUID?
    public private(set) var busyFindingIDs: Set<UUID> = []
    /// Last failed review/manual action, in plain words.
    public var actionError: String?
    /// Measurements recorded in this session, by finding (P04-T10, 04 §5.6).
    public private(set) var measurements: [UUID: [RecordedMeasurement]] = [:]
    /// Last failed "Add measurement", in plain words.
    public var measurementError: String?

    public let camera: any LensCamera

    // MARK: Dependencies

    @ObservationIgnored private let lens: any LensService
    @ObservationIgnored private let facts: (any ObservationFactsService)?
    @ObservationIgnored private let consentStore: any CloudConsentStoring
    @ObservationIgnored private let appVersion: String
    @ObservationIgnored private let announce: @MainActor (String) -> Void
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var analysisTask: Task<Void, Never>?
    @ObservationIgnored private var retryFrame: (frame: CapturedFrame, at: Date)?
    @ObservationIgnored private var isActive = false

    public init(
        lens: any LensService,
        facts: (any ObservationFactsService)? = nil,
        camera: any LensCamera,
        consentStore: any CloudConsentStoring = UserDefaultsConsentStore(),
        appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
        now: @escaping @Sendable () -> Date = { .now },
        announce: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        self.lens = lens
        self.facts = facts
        self.camera = camera
        self.consentStore = consentStore
        self.appVersion = appVersion
        self.now = now
        self.announce = announce
        mode = camera.supportsAnchoring ? .ar : .photo
    }

    // MARK: Derived

    /// Findings shown in the tray (rejected ones are gone from AR and the list).
    public var visibleItems: [Item] { items.filter { $0.finding.reviewState != .rejected } }
    public var findingCount: Int { visibleItems.count }
    public var confirmedUnpublished: [Item] {
        items.filter { $0.finding.reviewState.isConfirmed && $0.finding.publicationState != .published }
    }
    public var isAnalyzing: Bool { phase == .analyzing }
    /// Lens is on screen (between `appear()` and `disappear()`).
    public var isInLens: Bool { isActive }
    public var isManualMode: Bool { consent != .allowed }
    public var isMovingTooFast: Bool { mode == .ar && camera.isMovingTooFast }

    public var canAnalyze: Bool {
        onboarding == nil && consent == .allowed && phase != .analyzing && !isMovingTooFast
    }

    public func item(_ id: UUID) -> Item? { items.first { $0.id == id } }

    // MARK: Lifecycle

    /// Entering Lens: safety card (first use) → consent (per provider) → camera.
    public func appear() async {
        isActive = true
        if !consentStore.safetyCardSeen { onboarding = .safety }
        await loadProvider()
        if onboarding == nil { promptConsentIfNeeded() }
        startCameraIfReady()
    }

    /// Leaving Lens: cancel the request, stop AR. Markers are gone; findings stay in the tray ("Not placed").
    public func disappear() {
        isActive = false
        analysisTask?.cancel()
        analysisTask = nil
        if phase == .analyzing { phase = .idle }
        placingFindingID = nil
        camera.leave()
        markAllUnplaced(reason: .lensLeft)
    }

    public func acknowledgeSafety() {
        consentStore.safetyCardSeen = true
        onboarding = nil
        promptConsentIfNeeded()
        startCameraIfReady()
    }

    public func decideConsent(allow: Bool) {
        if allow, let provider {
            consentStore.allowedProviderId = provider.rawValue
            consentStore.declined = false
        } else {
            consentStore.declined = true
        }
        consent = consentStore.decision(for: provider)
        onboarding = nil
        startCameraIfReady()
    }

    /// "Cloud analysis…" in the Lens menu: shows the sheet again so the choice can be changed.
    public func reviewConsent() async {
        if provider == nil { await loadProvider() }
        if let provider { onboarding = .consent(provider) }
    }

    public func showSafetyCard() { onboarding = .safety }

    public func setMode(_ newMode: Mode) {
        guard newMode != mode, newMode == .photo || camera.supportsAnchoring else { return }
        analysisTask?.cancel()
        analysisTask = nil
        if phase == .analyzing { phase = .idle }
        placingFindingID = nil
        mode = newMode
        if newMode == .photo {
            camera.leave()
            markAllUnplaced(reason: .lensLeft)
        } else {
            startCameraIfReady()
        }
    }

    private func loadProvider() async {
        do {
            provider = try await lens.aiProvider()
            providerUnavailable = false
        } catch {
            providerUnavailable = true
        }
        consent = consentStore.decision(for: provider)
    }

    private func promptConsentIfNeeded() {
        if consent == .undecided, let provider { onboarding = .consent(provider) }
    }

    private func startCameraIfReady() {
        guard isActive, onboarding == nil, mode == .ar else { return }
        camera.start()
    }

    private func markAllUnplaced(reason: NotPlacedReason) {
        for i in items.indices where items[i].placement != .notApplicable {
            items[i].placement = .notPlaced(reason)
            items[i].markerId = nil
        }
    }

    // MARK: Analysis

    /// Analyze (AR): copies the current keyframe and uploads it. Non-blocking; one request at a time.
    public func analyze() {
        guard canAnalyze, mode == .ar else { return }
        phase = .analyzing
        analysisTask = Task { [weak self] in
            guard let self else { return }
            let frame: CapturedFrame
            do {
                frame = try await self.camera.captureKeyframe()
            } catch {
                if self.isActive { self.phase = .failed(.captureFailed) }
                return
            }
            await self.upload(frame)
        }
    }

    /// Photo mode (and the Simulator fixture images): analyse an already encoded photo.
    public func analyzePhoto(_ frame: CapturedFrame) {
        guard onboarding == nil, consent == .allowed, phase != .analyzing else { return }
        phase = .analyzing
        analysisTask = Task { [weak self] in await self?.upload(frame) }
    }

    /// Retry after a failure: re-sends the same keyframe within 60 s (same `clientFrameId`, the server re-runs it),
    /// otherwise takes a new one.
    public func retry() {
        guard case .failed = phase else { return }
        if let pending = retryFrame, now().timeIntervalSince(pending.at) <= SpatialKit.keyframeLifetime {
            phase = .idle
            guard consent == .allowed else { return }
            phase = .analyzing
            analysisTask = Task { [weak self] in await self?.upload(pending.frame) }
        } else {
            phase = .idle
            retryFrame = nil
            if mode == .ar { analyze() }
        }
    }

    public func dismissFailure() {
        if case .failed = phase { phase = .idle }
    }

    /// Waits for the in-flight analysis (tests).
    public func waitForAnalysis() async {
        await analysisTask?.value
    }

    private func upload(_ frame: CapturedFrame) async {
        retryFrame = (frame, now())
        do {
            let scanId = try await ensureScan()
            try Task.checkCancellation()
            let result = try await lens.analyze(scanId: scanId, frame: frame.upload)
            guard isActive, !Task.isCancelled else { return }
            retryFrame = nil
            phase = .idle
            await handle(result, frame: frame)
        } catch {
            guard isActive, !Task.isCancelled, (error as? DomainError) != .cancelled, !(error is CancellationError) else { return }
            phase = .failed(LensFailure(error))
        }
    }

    private func ensureScan() async throws -> UUID {
        if let scanId { return scanId }
        let handle = try await lens.createScan(NewScan(
            deviceTier: mode == .ar ? camera.deviceTier : .photoOnly,
            appVersion: appVersion,
            arSessionId: mode == .ar ? camera.arSessionId : nil
        ))
        scanId = handle.id
        return handle.id
    }

    private func handle(_ result: AnalysisResult, frame: CapturedFrame) async {
        evidence[result.frameId] = Evidence(
            jpeg: frame.upload.jpeg, width: frame.upload.meta.imageWidth, height: frame.upload.meta.imageHeight,
            clientFrameId: frame.upload.meta.clientFrameId, isFixture: result.isFixture
        )
        let anchoring = mode == .ar && frame.keyframeId != nil
        let newItems = result.findings.map { finding in
            Item(finding: finding, placement: anchoring ? .pending : .notApplicable, frameId: result.frameId)
        }
        items.append(contentsOf: newItems)
        shownFrameId = result.frameId
        lastResult = ResultSummary(
            frameId: result.frameId, count: result.findings.count, isFixture: result.isFixture, provider: result.provider,
            sceneQuality: result.sceneQuality, notSeenInFrame: result.notSeenInFrame, notices: result.notices,
            latencyMs: result.latencyMs
        )
        announce(Self.announcement(for: result))

        guard anchoring, let keyframeId = frame.keyframeId else { return }
        for item in newItems {
            guard isActive, mode == .ar else { break }
            guard let region = item.finding.region else {
                setPlacement(.notPlaced(.invalidRegion), for: item.id)
                continue
            }
            let placement = await camera.place(
                findingId: item.id, featureType: item.finding.featureType.rawValue, bbox: region.bbox, keyframeId: keyframeId
            )
            await apply(placement, to: item.id)
        }
        await camera.discardKeyframe(keyframeId)
    }

    static func announcement(for result: AnalysisResult) -> String {
        let prefix = result.isFixture ? L("Recorded demo result.") + " " : ""
        guard !result.findings.isEmpty else { return prefix + L("Last photo: no features suggested.") }
        let names = result.findings.map { LensText.featureName($0.featureType).lowercased() }.joined(separator: ", ")
        let count = result.findings.count
        return prefix + L("\(count) suggestions") + ": " + names + ". " + L("Open the findings list to review.")
    }

    // MARK: Placement

    private func setPlacement(_ placement: Placement, for id: UUID, markerId: UUID? = nil) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].placement = placement
        items[i].markerId = markerId
    }

    @discardableResult
    private func apply(_ placement: FindingPlacement, to id: UUID) async -> Bool {
        switch placement {
        case .placed(let record, let outcome):
            setPlacement(.placed(.make(rawValue: record.placementMethod.rawValue)), for: id, markerId: outcome.markerId)
            // Diagnostic record (06 §4.5); a failure here never blocks the user.
            try? await lens.recordAnchor(AnchorPlacementRecord(record, deviceModel: DeviceModel.identifier))
            return true
        case .notPlaced(let reason):
            setPlacement(.notPlaced(reason), for: id)
            return false
        }
    }

    /// **Place**: wait for a tap on the camera view.
    public func beginPlacing(_ id: UUID) {
        guard mode == .ar, item(id) != nil else { return }
        placingFindingID = id
    }

    public func cancelPlacing() { placingFindingID = nil }

    /// Tap-to-place at a point in the AR view (current frame).
    public func placeByTap(at point: CGPoint) async {
        guard let id = placingFindingID, let item = item(id) else { return }
        let placement = camera.placeByTap(findingId: id, featureType: item.finding.featureType.rawValue, at: point)
        if await apply(placement, to: id) {
            placingFindingID = nil
            announce(L("Placed: \(LensText.featureName(item.finding.featureType))"))
        } else if let reason = placement.reason {
            announce(LensText.notPlaced(reason))
        }
    }

    /// **Place at centre** — the VoiceOver / Switch Control alternative to tapping.
    public func placeAtCentre(_ id: UUID) async {
        guard mode == .ar, let item = item(id) else { return }
        let placement = camera.placeAtCentre(findingId: id, featureType: item.finding.featureType.rawValue)
        if await apply(placement, to: id) {
            placingFindingID = nil
            announce(L("Placed: \(LensText.featureName(item.finding.featureType))"))
        } else if let reason = placement.reason {
            announce(LensText.notPlaced(reason))
        }
    }

    // MARK: Review (T12)

    /// **Confirm**. With edits it is sent as a correction (the server records both as confirmed by a person).
    @discardableResult
    public func confirm(_ id: UUID, editedType: FeatureType? = nil, editedAttributes: FindingAttributes? = nil) async -> Bool {
        guard let item = item(id) else { return false }
        let changed = (editedType.map { $0 != item.finding.featureType } ?? false)
            || (editedAttributes.map { $0 != item.finding.attributes } ?? false)
        let request: ReviewRequest = changed
            ? .correct(editedType ?? item.finding.featureType, editedAttributes ?? item.finding.attributes)
            : .confirm
        return await review(id, request, announcement: L("Confirmed"))
    }

    /// **Save**: keep the edited type and attributes (a correction).
    @discardableResult
    public func save(_ id: UUID, type: FeatureType, attributes: FindingAttributes) async -> Bool {
        await review(id, .correct(type, attributes), announcement: L("Saved"))
    }

    /// **Not this**: reject; the marker is removed.
    @discardableResult
    public func reject(_ id: UUID) async -> Bool {
        let ok = await review(id, .reject, announcement: L("Removed"))
        if ok {
            camera.remove(findingId: id)
            setPlacement(.notApplicable, for: id)
            if placingFindingID == id { placingFindingID = nil }
        }
        return ok
    }

    private func review(_ id: UUID, _ request: ReviewRequest, announcement: String) async -> Bool {
        busyFindingIDs.insert(id)
        defer { busyFindingIDs.remove(id) }
        do {
            let updated = try await lens.review(findingId: id, request)
            if let i = items.firstIndex(where: { $0.id == id }) {
                var finding = updated
                finding.isFixture = finding.isFixture || items[i].finding.isFixture
                items[i].finding = finding
            }
            actionError = nil
            announce(announcement)
            return true
        } catch {
            actionError = Self.actionMessage(error)
            return false
        }
    }

    /// **Add feature** (manual entry; also the whole of manual mode).
    @discardableResult
    public func addManual(type: FeatureType, attributes: FindingAttributes, evidenceFrameId: UUID? = nil) async -> Finding? {
        do {
            let scanId = try await ensureScan()
            let finding = try await lens.addManualFinding(scanId: scanId, ManualFinding(
                featureType: type, attributes: attributes.restricted(to: type), evidenceFrameId: evidenceFrameId, observedAt: now()
            ))
            items.append(Item(finding: finding, placement: mode == .ar ? .notPlaced(nil) : .notApplicable, frameId: evidenceFrameId))
            actionError = nil
            announce(L("Added: \(LensText.featureName(type))"))
            return finding
        } catch {
            actionError = Self.actionMessage(error)
            return nil
        }
    }

    static func actionMessage(_ error: any Error) -> String {
        switch error as? DomainError {
        case .offline, .unreachable, .notConnected: L("Can't reach AccessLens. Check your connection and try again.")
        case .server(let code, _, _) where code == "conflict": L("This finding was already published and can't be changed here.")
        case .rateLimited: L("Too many requests in a short time. Try again in a minute.")
        default: L("That didn't work. Try again.")
        }
    }

    // MARK: Measurements (P04-T10)

    /// Quantities that can be measured on this finding's saved feature type (empty: none, or no service).
    public func measurableQuantities(_ id: UUID) -> [MeasurementQuantity] {
        guard facts != nil, let item = item(id), item.finding.reviewState != .rejected else { return [] }
        return MeasurementQuantity.applicable(to: item.finding.featureType)
    }

    /// **Add measurement**: sent to the finding's observation (a private draft of this person, or a published one).
    @discardableResult
    public func addMeasurement(_ id: UUID, _ measurement: NewMeasurement) async -> Bool {
        guard let facts, let item = item(id) else { return false }
        guard measurement.isValid(for: item.finding.featureType) else {
            measurementError = L("Check the value and unit for this measurement.")
            return false
        }
        busyFindingIDs.insert(id)
        defer { busyFindingIDs.remove(id) }
        do {
            let recorded = try await facts.addMeasurement(observationID: id, measurement)
            measurements[id, default: []].append(recorded)
            measurementError = nil
            announce(L("Measurement added"))
            return true
        } catch {
            measurementError = Self.measurementMessage(error)
            return false
        }
    }

    static func measurementMessage(_ error: any Error) -> String {
        switch error as? DomainError {
        case .offline, .unreachable, .notConnected: L("Can't reach AccessLens. Check your connection and try again.")
        case .notFound: L("This finding isn't available any more.")
        case .some(let e) where e.isForbidden: L("Only contributors can add measurements to published findings.")
        case .server(let code, _, _) where code == "validation_failed": L("Check the value and unit for this measurement.")
        case .server(let code, _, _) where code == "stale_state": L("This finding was removed, so it can't take measurements.")
        case .rateLimited: L("Too many requests in a short time. Try again in a minute.")
        default: L("That didn't work. Try again.")
        }
    }

    // MARK: Save to place

    /// Hand-off for the save-to-place flow; `nil` until there is a scan.
    public func captureDraft() -> CaptureDraft? {
        guard let scanId else { return nil }
        var images: [UUID: Data] = [:]
        for e in evidence.values { images[e.clientFrameId] = e.jpeg }
        return CaptureDraft(scanId: scanId, evidenceImages: images)
    }

    /// After the capture flow: pull review and publication states from the server.
    public func refreshFromServer() async {
        guard let scanId, let detail = try? await lens.scan(id: scanId) else { return }
        let byId = Dictionary(uniqueKeysWithValues: detail.findings.map { ($0.id, $0) })
        for i in items.indices {
            if var updated = byId[items[i].id] {
                updated.isFixture = updated.isFixture || items[i].finding.isFixture
                items[i].finding = updated
            }
        }
        let known = Set(items.map(\.id))
        for finding in detail.findings where !known.contains(finding.id) {
            items.append(Item(finding: finding, placement: .notApplicable, frameId: finding.evidenceFrameId))
        }
    }
}
