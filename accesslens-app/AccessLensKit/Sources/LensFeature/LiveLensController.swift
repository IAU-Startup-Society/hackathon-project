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
    /// Recent cloud round-trip times as measured by the app (ms), for the diagnostics panel and recorder.
    public private(set) var cloudLatencies: [Int] = []
    /// Failed cloud calls by kind (offline, rate_limited, timeout, …).
    public private(set) var cloudErrors: [String: Int] = [:]
    /// Diagnostics panel + metrics file (per device).
    public var showMeasurements: Bool {
        didSet {
            defaults.set(showMeasurements, forKey: Keys.measurements)
            if showMeasurements, recorder == nil, isRunning { recorder = LiveMetricsRecorder() }
        }
    }
    public var metricsFileName: String? { recorder?.fileName }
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
    @ObservationIgnored private var lastPassageBlocked: Bool?
    @ObservationIgnored private var lastAlertAt: TimeInterval = 0
    @ObservationIgnored private let haptic = UINotificationFeedbackGenerator()
    @ObservationIgnored private var engineResult: Result<SegmentationEngine, SegmentationError>?
    @ObservationIgnored private var recorder: LiveMetricsRecorder?
    @ObservationIgnored private var isRunning = false
    /// Client-side limit for one live call (slow networks): the result would be stale anyway.
    @ObservationIgnored var cloudTimeout: Duration = .seconds(12)

    enum Keys {
        static let haptics = "al.live.haptics"
        static let spoken = "al.live.spoken"
        static let cloudConsent = "al.live.cloudConsent.v1"
        static let measurements = "al.live.showMeasurements"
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
        showMeasurements = defaults.bool(forKey: Keys.measurements)
        applyNeeds() // wheelchair default until a profile or a choice arrives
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
        isRunning = true
        if recorder == nil, showMeasurements || LiveMetricsRecorder.forcedOn { recorder = LiveMetricsRecorder() }
        updateCloudAvailability()
        startLoop()
    }

    /// Leaving Lens / background: stop capture and inference, cancel the in-flight request, forget the session.
    public func stop() {
        loop?.cancel(); loop = nil
        request?.cancel(); request = nil
        scheduler.reset()
        pipeline.stop()
        isRunning = false
        recorder?.close()
        recorder = nil
        alerted = [:]
        lastPassageBlocked = nil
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
        // Readable label: the template a profile was made from ("Manual wheelchair"), else the profile's own name.
        let label = body.flatMap { b in b.template.flatMap { $0 == .custom ? nil : LiveText.templateName($0) } } ?? name
        profileNeeds = body.map { MobilityNeeds(profile: $0, name: label) } ?? .unspecified
        hasActiveProfile = body != nil
        applyNeeds()
    }

    /// Whether the person has an active AccessDNA profile (else Lens assesses for the wheelchair default).
    public private(set) var hasActiveProfile = false
    /// Path first: with no profile and no choice, Lens assesses for a manual wheelchair (template defaults, labelled
    /// "default" — nothing is assumed about the person's own device or body).
    public var usesWheelchairDefault: Bool { overrideTemplate == nil && !hasActiveProfile }

    /// "Assess for…" in Lens: a template's defaults (editable in Me → profiles), or nil for the active profile.
    public func setOverride(_ key: ProfileTemplateKey?) {
        overrideTemplate = key
        applyNeeds()
    }

    private func applyNeeds() {
        if usesWheelchairDefault {
            pipeline.needs = MobilityNeeds(profile: ProfileTemplate.template(.manualWheelchair).makeBody(), name: L("Wheelchair (default)"))
        } else if let key = overrideTemplate {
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
        recorder?.sampleIfDue(self)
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
            let started = ContinuousClock.now
            do {
                let result = try await Self.withTimeout(self.cloudTimeout) { [lens = self.lens] in try await lens.analyzeLive(upload) }
                guard !Task.isCancelled, self.scheduler.didSucceed(frameID: c.frameID) else { return }
                self.cloudCalls += 1
                self.lastCloudLatencyMs = result.latencyMs
                let rtt = started.duration(to: .now)
                self.cloudLatencies.append(Int(rtt.components.seconds * 1000 + rtt.components.attoseconds / 1_000_000_000_000_000))
                if self.cloudLatencies.count > 200 { self.cloudLatencies.removeFirst() }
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
                let (state, retry, kind) = Self.cloudFailure(error, now: Date())
                self.cloud = state
                self.cloudErrors[kind, default: 0] += 1
                self.scheduler.didFail(frameID: c.frameID, now: ProcessInfo.processInfo.systemUptime, retryAfter: retry)
            }
        }
    }

    struct CloudTimeout: Error {}

    /// Runs `operation`, cancelling it after `limit` (throws `CloudTimeout`).
    static func withTimeout<T: Sendable>(_ limit: Duration, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: limit)
                throw CloudTimeout()
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }

    /// Maps a failed live call to the cloud state, an extra wait before the next call, and a counter key.
    /// Local detection is never affected by any of these.
    static func cloudFailure(_ error: any Error, now: Date) -> (CloudState, TimeInterval?, String) {
        if error is CloudTimeout { return (.unavailable, 10, "timeout") }
        switch LensFailure(error) {
        case .offline: return (.offline, nil, "offline")
        case .rateLimited(let s):
            let wait = TimeInterval(s ?? 60)
            return (.rateLimited(until: now.addingTimeInterval(wait)), wait, "rate_limited")
        case .budgetExceeded: return (.budgetExceeded, 3600, "budget_exceeded")
        case .inProgress: return (.idle, 2, "in_progress")
        case .timeout: return (.unavailable, nil, "server_timeout")
        case .invalidOutput: return (.unavailable, nil, "invalid_output")
        case .providerUnavailable: return (.unavailable, nil, "provider_unavailable")
        default: return (.unavailable, nil, "other")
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
        // Path first: one notice when the passage state changes in a way that matters (candidate ↔ blocked), at most
        // every 4 s — never every frame.
        let blocked: Bool? = switch pipeline.passage {
        case .candidate: false
        case .blocked: true
        default: nil
        }
        if let blocked, blocked != lastPassageBlocked, now - lastAlertAt >= 4 {
            let wasKnown = lastPassageBlocked != nil
            lastPassageBlocked = blocked
            if wasKnown || blocked {
                lastAlertAt = now
                if hapticsEnabled { haptic.notificationOccurred(blocked ? .warning : .success) }
                if spokenAlertsEnabled { announce(PassageSummary.make(pipeline.passage, status: status, needs: needs).title) }
                return
            }
        }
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
