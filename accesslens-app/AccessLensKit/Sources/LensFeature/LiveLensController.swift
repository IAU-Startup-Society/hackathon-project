import Domain
import Foundation
import Observation
import SpatialKit
import UIKit

/// Live 2.0 Lens controller (docs/live-2/phases/phase-01, -05): automatic scanning lifecycle, live status, cloud
/// semantic scheduling (one request in flight, gated, backoff), mobility needs, and optional haptic/spoken alerts.
///
/// Local on-device scanning starts by itself when Lens is visible; it needs no network and no consent (nothing leaves
/// the phone). Live **cloud** frames need their own opt-in (`LiveCloudConsent`), separate from the one-photo Analyze
/// consent, because the existing consent text promises a photo leaves only on Analyze.
@MainActor
@Observable
public final class LiveLensController {
    public enum CloudState: Equatable, Sendable {
        /// Person has not opted in to live cloud frames (or the base cloud consent is off).
        case off
        case idle
        case analysing
        case offline
        case rateLimited(until: Date)
        case budgetExceeded
        case unavailable
    }

    /// The single status shown in the LIVE chip (docs/live-2/phases/phase-01 §Statuses).
    public enum Status: Equatable, Sendable {
        case starting
        case live
        case liveLocalOnly
        case liveCloudLimited
        /// No local model: only cloud hints every few seconds, shown as approximate boxes.
        case cloudOnly
        case paused
        case trackingLimited
        case unavailable(Reason)

        public enum Reason: Equatable, Sendable { case noAR, noModelNoCloud, modelFailed, overheated }
    }

    public let pipeline: LiveVisionPipeline
    public private(set) var cloud: CloudState = .off
    public private(set) var lastCloudLatencyMs: Int?
    public private(set) var cloudCalls = 0
    public private(set) var lastCloudIsFixture = false
    public private(set) var isPaused = false
    /// The assessment override chosen in Lens ("Assess for…"); nil = the active AccessDNA profile.
    public private(set) var overrideTemplate: ProfileTemplateKey?
    public private(set) var profileNeeds: MobilityNeeds = .unspecified
    public var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics) } }
    public var spokenAlertsEnabled: Bool { didSet { defaults.set(spokenAlertsEnabled, forKey: Keys.spoken) } }
    public private(set) var liveCloudConsent: LiveCloudConsent

    @ObservationIgnored private let lens: any LensService
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let announce: @MainActor (String) -> Void
    @ObservationIgnored private var scheduler = CloudScheduler()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var request: Task<Void, Never>?
    @ObservationIgnored private var baseConsentAllowed = false
    @ObservationIgnored private var alerted: [Int: TimeInterval] = [:]
    @ObservationIgnored private var lastAlertAt: TimeInterval = 0
    @ObservationIgnored private let haptic = UINotificationFeedbackGenerator()
    @ObservationIgnored private var engineResult: Result<SegmentationEngine, SegmentationError>?

    enum Keys {
        static let haptics = "al.live.haptics"
        static let spoken = "al.live.spoken"
        static let cloudConsent = "al.live.cloudConsent.v1"
    }

    public enum LiveCloudConsent: String, Sendable { case undecided, allowed, declined }

    public init(
        pipeline: LiveVisionPipeline, lens: any LensService, defaults: UserDefaults = .standard,
        announce: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        self.pipeline = pipeline
        self.lens = lens
        self.defaults = defaults
        self.announce = announce
        hapticsEnabled = defaults.object(forKey: Keys.haptics) as? Bool ?? true
        spokenAlertsEnabled = defaults.object(forKey: Keys.spoken) as? Bool ?? false
        liveCloudConsent = LiveCloudConsent(rawValue: defaults.string(forKey: Keys.cloudConsent) ?? "") ?? .undecided
    }

    // MARK: Status

    public var status: Status {
        if isPaused { return .paused }
        let cloudOK = cloud == .idle || cloud == .analysing
        switch pipeline.status {
        case .arUnavailable: return .unavailable(.noAR)
        case .throttled: return .unavailable(.overheated)
        case .modelMissing, .modelFailed:
            if cloudOK { return .cloudOnly }
            return pipeline.status == .modelMissing ? .unavailable(.noModelNoCloud) : .unavailable(.modelFailed)
        case .idle, .starting: return .starting
        case .paused: return .paused
        case .running:
            if pipeline.trackingState.isLimited { return .trackingLimited }
            switch cloud {
            case .idle, .analysing: return .live
            case .off: return .liveLocalOnly
            case .offline, .rateLimited, .budgetExceeded, .unavailable: return .liveCloudLimited
            }
        }
    }

    public var needs: MobilityNeeds { pipeline.needs }

    /// Whether to show the one-time live-cloud opt-in card.
    public var shouldOfferCloud: Bool { liveCloudConsent == .undecided && baseConsentAllowed && !isPaused }

    // MARK: Lifecycle (driven by LensContent)

    /// Lens visible and camera running: start local scanning automatically; cloud follows consent.
    public func start(cloudConsentAllowed: Bool) {
        baseConsentAllowed = cloudConsentAllowed
        if engineResult == nil { engineResult = LiveVisionPipeline.makeEngine() }
        pipeline.start(engineResult: engineResult)
        isPaused = false
        updateCloudAvailability()
        startLoop()
    }

    /// Leaving Lens / background: stop capture and inference, cancel the in-flight request, forget the session.
    public func stop() {
        loop?.cancel(); loop = nil
        request?.cancel(); request = nil
        scheduler.reset()
        pipeline.stop()
        alerted = [:]
        if cloud == .analysing { cloud = .idle }
    }

    public func pause() {
        isPaused = true
        request?.cancel(); request = nil
        scheduler.reset()
        pipeline.pause()
        announce(L("Scanning paused"))
    }

    public func resume() {
        isPaused = false
        pipeline.resume()
        announce(L("Scanning resumed"))
    }

    /// Optional manual refresh: send the current frame to the cloud now (still one in flight, still gated by limits).
    public func refreshNow() {
        guard !isPaused else { return }
        scheduler.reset()
    }

    public func setBaseConsent(_ allowed: Bool) {
        baseConsentAllowed = allowed
        updateCloudAvailability()
    }

    public func decideLiveCloud(allow: Bool) {
        liveCloudConsent = allow ? .allowed : .declined
        defaults.set(liveCloudConsent.rawValue, forKey: Keys.cloudConsent)
        updateCloudAvailability()
    }

    private func updateCloudAvailability() {
        let allowed = baseConsentAllowed && liveCloudConsent == .allowed
        if !allowed {
            request?.cancel(); request = nil
            scheduler.reset()
            cloud = .off
        } else if cloud == .off {
            cloud = .idle
        }
    }

    // MARK: Needs

    public func setProfile(_ body: NeedsProfileBody?, name: String?) {
        profileNeeds = body.map { MobilityNeeds(profile: $0, name: name) } ?? .unspecified
        applyNeeds()
    }

    /// "Assess for…" in Lens: a template's defaults (editable in Me → profiles), or nil for the active profile.
    public func setOverride(_ key: ProfileTemplateKey?) {
        overrideTemplate = key
        applyNeeds()
    }

    private func applyNeeds() {
        if let key = overrideTemplate {
            pipeline.needs = MobilityNeeds(profile: ProfileTemplate.template(key).makeBody(), name: LiveText.templateName(key))
        } else {
            pipeline.needs = profileNeeds
        }
    }

    // MARK: Cloud loop

    private func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        alertIfNeeded()
        guard !isPaused, cloud != .off, request == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if case .rateLimited(let until) = cloud, Date() < until { return }
        guard scheduler.decide(now: now, pose: pipeline.currentPose, confirmedTrackIDs: pipeline.visibleTrackIDs) == .send else { return }
        let needs = pipeline.needs.cloudCodes
        request = Task { [weak self] in
            guard let self else { return }
            defer { self.request = nil }
            guard let c = await self.pipeline.cloudCandidate(), !Task.isCancelled else { return }
            self.scheduler.didSend(frameID: c.frameID, now: now, pose: self.pipeline.currentPose, trackIDs: Set(c.snapshot.trackBoxes.keys))
            self.cloud = .analysing
            let upload = LiveFrameUpload(
                frameId: c.frameID, capturedAt: Date(), jpeg: c.jpeg, width: c.size.width, height: c.size.height, needs: needs,
                localDetections: c.detections.map { LiveLocalDetection(trackRef: $0.ref, localLabel: Self.wireLabel($0.label), box: $0.box.array.map(Self.clamp01), inEstimatedPath: $0.inPath) }
            )
            do {
                let result = try await self.lens.analyzeLive(upload)
                guard !Task.isCancelled, self.scheduler.didSucceed(frameID: c.frameID) else { return }
                self.cloudCalls += 1
                self.lastCloudLatencyMs = result.latencyMs
                self.lastCloudIsFixture = result.isFixture
                self.cloud = .idle
                self.pipeline.applyCloud(
                    frameID: c.frameID,
                    observations: result.observations.map {
                        CloudObservationCode(trackRef: $0.trackRef, category: $0.category, kind: $0.kind, box: $0.box, pathRelation: $0.pathRelation, impact: $0.impact)
                    },
                    isFixture: result.isFixture, now: ProcessInfo.processInfo.systemUptime
                )
            } catch {
                guard !Task.isCancelled else { return }
                let failure = LensFailure(error)
                var retry: TimeInterval?
                switch failure {
                case .offline: self.cloud = .offline
                case .rateLimited(let s): retry = TimeInterval(s ?? 60); self.cloud = .rateLimited(until: Date().addingTimeInterval(retry!))
                case .budgetExceeded: self.cloud = .budgetExceeded; retry = 3600
                case .inProgress: self.cloud = .idle; retry = 2
                default: self.cloud = .unavailable
                }
                self.scheduler.didFail(frameID: c.frameID, now: ProcessInfo.processInfo.systemUptime, retryAfter: retry)
            }
        }
    }

    static func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }

    /// Lower-case wire label (`^[a-z0-9 ()_-]{1,32}$`).
    static func wireLabel(_ s: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789 ()_-")
        let cleaned = String(s.lowercased().filter { allowed.contains($0) }.prefix(32))
        return cleaned.isEmpty ? "unknown" : cleaned
    }

    // MARK: Alerts (optional, with cooldown and de-duplication)

    private func alertIfNeeded() {
        guard !isPaused, hapticsEnabled || spokenAlertsEnabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastAlertAt >= 4 else { return }
        let fresh = pipeline.items.first { item in
            item.track.assessment?.state == .observedObstruction && (alerted[item.id].map { now - $0 > 20 } ?? true)
        }
        guard let item = fresh else { return }
        alerted[item.id] = now
        lastAlertAt = now
        if hapticsEnabled { haptic.notificationOccurred(.warning) }
        if spokenAlertsEnabled { announce(LiveText.spokenAlert(item)) }
    }
}
