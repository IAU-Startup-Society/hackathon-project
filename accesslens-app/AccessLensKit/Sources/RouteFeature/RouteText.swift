import Domain
import Foundation

/// User-facing text of AccessPath (routes, navigation, reports). Every string lives in this module's
/// `Localizable.xcstrings` (en + tr). Plain language; nothing here may call a route "safe" or "100% accessible": a
/// verified route only has recorded evidence for the user's settings (docs/indoor-platform/04).
enum RouteText {
    /// The bundle strings are looked up in: the module bundle (system language), or one language's `.lproj` in tests.
    nonisolated(unsafe) static var bundle: Bundle = .module

    /// The module's resource bundle (tests look up single languages in it).
    static var moduleBundle: Bundle { .module }

    /// Tests: resolve strings in one language (`"en"`, `"tr"`) regardless of the device language.
    static func useLanguage(_ code: String) {
        bundle = Bundle.module.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .module
    }

    // MARK: Common

    static var tryAgain: String { String(localized: "Try again", bundle: bundle) }
    static var close: String { String(localized: "Close", bundle: bundle) }
    static var cancel: String { String(localized: "Cancel", bundle: bundle) }
    static var done: String { String(localized: "Done", bundle: bundle) }
    static var loading: String { String(localized: "Loading…", bundle: bundle) }
    static var schematic: String { String(localized: "Schematic — not to scale", bundle: bundle, comment: "The indoor map has no real geometry") }
    static var noFloor: String { String(localized: "No floor recorded", bundle: bundle) }
    static var disclaimer: String {
        String(localized: "Prototype guidance from mapped data. Not a safety guarantee — check conditions on site.", bundle: bundle)
    }

    static func floor(_ label: String) -> String { String(localized: "Floor: \(label)", bundle: bundle) }

    static func error(_ error: DomainError) -> String {
        switch error {
        case .offline: String(localized: "You're offline. Check your connection.", bundle: bundle)
        case .unreachable: String(localized: "The server can't be reached right now.", bundle: bundle)
        case .rateLimited: String(localized: "Too many requests. Wait a moment and try again.", bundle: bundle)
        case .notFound: String(localized: "This was not found in the mapped data.", bundle: bundle)
        case let e where e.isForbidden: String(localized: "Only contributors can do this.", bundle: bundle)
        default: String(localized: "Something went wrong. Try again.", bundle: bundle)
        }
    }

    // MARK: Entry card

    static var entryTitle: String { String(localized: "Indoor route", bundle: bundle, comment: "Place page card heading") }
    static var planRoute: String { String(localized: "Plan an accessible route", bundle: bundle) }
    static var entryFailed: String { String(localized: "Couldn't load the indoor map of this place.", bundle: bundle) }

    static func currentConditions(_ count: Int) -> String {
        count == 0
            ? String(localized: "Current conditions: no reports", bundle: bundle)
            : String(localized: "Current conditions: \(count) reports", bundle: bundle, comment: "Number of open barrier reports")
    }

    static func checkpointCount(_ count: Int) -> String { String(localized: "\(count) checkpoints", bundle: bundle) }
    static func connectionCount(_ count: Int) -> String { String(localized: "\(count) connections", bundle: bundle) }
    static var schematicShort: String { String(localized: "schematic", bundle: bundle, comment: "Coverage line: the map is schematic") }

    static func coverage(_ coverage: IndoorGraphCoverage) -> String {
        [checkpointCount(coverage.checkpoints), connectionCount(coverage.connections), schematicShort].joined(separator: " · ")
    }

    static func notReachable(_ count: Int) -> String {
        String(localized: "\(count) checkpoints are not linked yet", bundle: bundle, comment: "Isolated checkpoints in the graph")
    }

    // MARK: Planner

    static var plannerTitle: String { String(localized: "Plan a route", bundle: bundle) }
    static var start: String { String(localized: "Start", bundle: bundle) }
    static var destination: String { String(localized: "Destination", bundle: bundle) }
    static var chooseStart: String { String(localized: "Choose start", bundle: bundle) }
    static var chooseDestination: String { String(localized: "Choose destination", bundle: bundle) }
    static var swap: String { String(localized: "Swap start and destination", bundle: bundle) }
    static var planButton: String { String(localized: "Plan route", bundle: bundle) }
    static var planning: String { String(localized: "Planning…", bundle: bundle) }
    static var searchCheckpoints: String { String(localized: "Search checkpoints", bundle: bundle) }
    static var noMatches: String { String(localized: "No checkpoint matches your search.", bundle: bundle) }
    static var selected: String { String(localized: "Selected", bundle: bundle) }
    static var primaryEntrance: String { String(localized: "Main entrance", bundle: bundle) }
    static var planFailed: String { String(localized: "Couldn't plan the route.", bundle: bundle) }

    static func forProfile(_ name: String) -> String { String(localized: "For: \(name)", bundle: bundle, comment: "Active needs profile") }
    static var noProfile: String {
        String(localized: "For: no needs profile — only closures and unknown links are checked. Set up a profile in the Me tab.", bundle: bundle)
    }

    // MARK: Result

    static var resultTitle: String { String(localized: "Route", bundle: bundle) }

    static func headline(_ status: RouteStatus) -> String {
        switch status {
        case .verifiedRoute: String(localized: "Route with verified conditions for your needs", bundle: bundle)
        case .routeWithUnknowns: String(localized: "Possible route — some conditions are not verified", bundle: bundle)
        case .noCompatibleRoute: String(localized: "No route matches your needs in the mapped data", bundle: bundle)
        case .notConnected: String(localized: "These points are not connected in the mapped data yet", bundle: bundle)
        case .sameCheckpoint: String(localized: "Start and destination are the same checkpoint", bundle: bundle)
        case .unknown: String(localized: "This app version can't show this route result", bundle: bundle)
        }
    }

    static func unknownCount(_ count: Int) -> String {
        String(localized: "\(count) conditions are not verified. Check them before you go.", bundle: bundle)
    }

    static var verifiedSubline: String {
        String(localized: "Every critical condition for your settings has recorded evidence.", bundle: bundle)
    }

    static var notConnectedSubline: String {
        String(localized: "Nobody has recorded a link between them. This does not mean there is no way.", bundle: bundle)
    }

    static func using(_ parts: [String]) -> String {
        let list = parts.joined(separator: ", ")
        return String(localized: "Using: \(list) — your settings", bundle: bundle, comment: "Profile settings applied to the route")
    }

    static var noConstraints: String {
        String(localized: "Your profile has no route settings — only closures and unknown links are checked.", bundle: bundle)
    }

    static var stepFree: String { String(localized: "step-free", bundle: bundle) }
    static func maxSteps(_ count: Int) -> String { String(localized: "at most \(count) steps", bundle: bundle) }
    static func clearWidth(_ value: String) -> String { String(localized: "clear width \(value)", bundle: bundle) }
    static func rampSlope(_ value: String) -> String { String(localized: "ramp slope up to \(value)", bundle: bundle) }
    static var noObstructions: String { String(localized: "no obstructions", bundle: bundle) }
    static var evenSurfaces: String { String(localized: "firm, even surfaces", bundle: bundle) }

    static var stepsHeading: String { String(localized: "Steps", bundle: bundle) }
    static var alternativeHeading: String { String(localized: "Alternative with fewer stops — not verified", bundle: bundle) }
    static var alternativeExplanation: String {
        String(localized: "A shorter way exists in the mapped data, but some conditions on it are not verified. It is shown separately and is not the route above.", bundle: bundle)
    }
    static var blockersHeading: String { String(localized: "Why there is no route", bundle: bundle) }
    static var blockedPathHeading: String { String(localized: "Shortest mapped path — explanation only, not directions", bundle: bundle) }

    static func routeSummary(stops: Int, floorChanges: Int) -> String {
        stopCount(stops) + " · " + floorChangeCount(floorChanges)
    }

    static func stopCount(_ count: Int) -> String { String(localized: "\(count) stops", bundle: bundle) }
    static func floorChangeCount(_ count: Int) -> String { String(localized: "\(count) floor changes", bundle: bundle) }

    static func recordedLength(_ metres: String) -> String { String(localized: "\(metres) recorded length", bundle: bundle) }
    static func graphVersion(_ version: Int) -> String { String(localized: "Map version \(version)", bundle: bundle) }
    static func conditionsAsOf(_ time: String) -> String { String(localized: "Conditions as of \(time)", bundle: bundle) }
    static var conditionsChanged: String { String(localized: "Conditions changed — re-check route", bundle: bundle) }
    static var replan: String { String(localized: "Re-check route", bundle: bundle) }
    static var previewJourney: String { String(localized: "Preview journey", bundle: bundle) }
    static var startNavigation: String { String(localized: "Start navigation", bundle: bundle) }
    static var reportProblem: String { String(localized: "Report a problem", bundle: bundle) }
    static var viewPhoto: String { String(localized: "View photo", bundle: bundle) }

    static func stepNumber(_ number: Int) -> String { String(localized: "Stop \(number)", bundle: bundle, comment: "Position of a checkpoint in the route") }
    static func stepOf(_ number: Int, _ total: Int) -> String { String(localized: "Stop \(number) of \(total)", bundle: bundle) }

    // MARK: Instructions (only from mode and checkpoint names — no distances or turns)

    static func startAt(_ name: String) -> String { String(localized: "Start at \(name)", bundle: bundle) }

    static func instruction(_ mode: ConnectionMode, to name: String) -> String {
        switch mode {
        case .walkway: String(localized: "Go along the walkway to \(name)", bundle: bundle)
        case .door: String(localized: "Go through the door to \(name)", bundle: bundle)
        case .ramp: String(localized: "Take the ramp to \(name)", bundle: bundle)
        case .stairs: String(localized: "Take the stairs to \(name)", bundle: bundle)
        case .elevator: String(localized: "Take the elevator to \(name)", bundle: bundle)
        case .platformLift: String(localized: "Take the platform lift to \(name)", bundle: bundle)
        case .escalator: String(localized: "Take the escalator to \(name)", bundle: bundle)
        case .notSure, .unknown: String(localized: "Continue to \(name) — how this link is made is not recorded", bundle: bundle)
        }
    }

    static func modeLabel(_ mode: ConnectionMode) -> String {
        switch mode {
        case .walkway: String(localized: "Walkway", bundle: bundle)
        case .door: String(localized: "Door", bundle: bundle)
        case .ramp: String(localized: "Ramp", bundle: bundle)
        case .stairs: String(localized: "Stairs", bundle: bundle)
        case .elevator: String(localized: "Elevator", bundle: bundle)
        case .platformLift: String(localized: "Platform lift", bundle: bundle)
        case .escalator: String(localized: "Escalator", bundle: bundle)
        case .notSure, .unknown: String(localized: "Link type not recorded", bundle: bundle)
        }
    }

    static func modeSymbol(_ mode: ConnectionMode?) -> String {
        switch mode {
        case .none: "mappin.circle"
        case .door: "door.left.hand.open"
        case .ramp: "arrow.up.right"
        case .stairs: "figure.stairs"
        case .elevator, .platformLift: "arrow.up.arrow.down.square"
        case .escalator: "figure.stairs"
        default: "arrow.forward"
        }
    }

    // MARK: Assessments

    static func rowStyleLabel(_ style: AssessmentRowStyle) -> String {
        switch style {
        case .verified: String(localized: "Verified", bundle: bundle)
        case .notVerified: String(localized: "Not verified", bundle: bundle)
        case .mismatch: String(localized: "Doesn't match your needs", bundle: bundle)
        case .note: String(localized: "Note", bundle: bundle)
        }
    }

    static func severity(_ severity: RouteAssessmentSeverity) -> String? {
        switch severity {
        case .blocking: String(localized: "applies to everyone", bundle: bundle)
        case .critical: String(localized: "must have", bundle: bundle)
        case .important: String(localized: "important to you", bundle: bundle)
        case .preferred: String(localized: "nice to have", bundle: bundle)
        case .info, .unknown: nil
        }
    }

    static func detail(_ detail: RouteUnknownDetail) -> String? {
        switch detail {
        case .noMeasurement: String(localized: "no measurement", bundle: bundle)
        case .methodNotAccepted: String(localized: "measurement method not accepted", bundle: bundle)
        case .evidenceStale: String(localized: "evidence is old", bundle: bundle)
        case .measurementBorderline: String(localized: "measurement is borderline", bundle: bundle)
        case .conflictingMeasurements: String(localized: "measurements disagree", bundle: bundle)
        case .conflictingEvidence: String(localized: "records disagree", bundle: bundle)
        default: nil
        }
    }

    /// Short text of one assessment. `value` / `limit` are already formatted with their unit.
    static func assessment(_ reason: RouteReason, value: String?, limit: String?) -> String {
        switch reason {
        case .stairsNotStepFree: return String(localized: "Stairs — not step-free", bundle: bundle)
        case .escalatorNotStepFree: return String(localized: "Escalator — not step-free", bundle: bundle)
        case .stepsExceedLimit:
            if let value, let limit { return String(localized: "\(value) steps — more than your limit of \(limit)", bundle: bundle) }
            return String(localized: "More steps than your limit", bundle: bundle)
        case .stepsWithinLimit:
            if let value { return String(localized: "\(value) steps — within your limit", bundle: bundle) }
            return String(localized: "Steps within your limit", bundle: bundle)
        case .stepCountUnknown: return String(localized: "Number of steps not recorded", bundle: bundle)
        case .entranceNotStepFree: return String(localized: "Entrance has steps", bundle: bundle)
        case .entranceStepFree: return String(localized: "Step-free entrance recorded", bundle: bundle)
        case .rampTooSteep: return String(localized: "Ramp steeper than your limit", bundle: bundle)
        case .rampSlopeWithinLimit: return String(localized: "Ramp slope within your limit", bundle: bundle)
        case .rampSlopeUnknown: return String(localized: "Ramp slope not measured", bundle: bundle)
        case .widthBelowMinimum:
            if let value, let limit { return String(localized: "Clear width \(value) — below the \(limit) you need", bundle: bundle) }
            return String(localized: "Narrower than you need", bundle: bundle)
        case .widthWithinLimit:
            if let value, let limit { return String(localized: "Clear width \(value) — enough for your \(limit)", bundle: bundle) }
            return String(localized: "Clear width enough for you", bundle: bundle)
        case .widthUnknown: return String(localized: "Clear width not measured", bundle: bundle)
        case .elevatorOutOfService: return String(localized: "Elevator reported out of service", bundle: bundle)
        case .elevatorInService: return String(localized: "Elevator recorded as working", bundle: bundle)
        case .elevatorStatusNotRecentlyConfirmed: return String(localized: "Elevator status not confirmed recently", bundle: bundle)
        case .obstructionBlocksPassage: return String(localized: "Obstruction blocks the way", bundle: bundle)
        case .obstructionReported: return String(localized: "Obstruction reported — not confirmed", bundle: bundle)
        case .surfaceIssue: return String(localized: "Surface problem recorded", bundle: bundle)
        case .surfaceConfirmed: return String(localized: "Surface recorded as firm and even", bundle: bundle)
        case .surfaceUnknown: return String(localized: "Surface not recorded", bundle: bundle)
        case .thresholdPresent: return String(localized: "Threshold at the door", bundle: bundle)
        case .connectionModeUnknown: return String(localized: "How this link is made is not recorded", bundle: bundle)
        case .reportConfirmedClosure: return String(localized: "Confirmed report: closed", bundle: bundle)
        case .reportConfirmedCondition: return String(localized: "Confirmed report of a problem", bundle: bundle)
        case .reportUnconfirmed: return String(localized: "Unconfirmed report — not checked yet", bundle: bundle)
        case .reportStale: return String(localized: "Older report — needs recheck, status unknown", bundle: bundle)
        default: return String(localized: "Other condition (\(reason.rawValue))", bundle: bundle)
        }
    }

    // MARK: Blockers (plain words; `place` is "between A and B" or "at A")

    static func between(_ a: String, _ b: String) -> String { String(localized: "between \(a) and \(b)", bundle: bundle) }
    static func at(_ name: String) -> String { String(localized: "at \(name)", bundle: bundle) }
    static var somewhere: String { String(localized: "on this path", bundle: bundle) }

    static func blocker(_ reason: RouteReason, place: String, limit: String?) -> String {
        switch reason {
        case .stairsNotStepFree: return String(localized: "Stairs \(place) — you need step-free access.", bundle: bundle)
        case .escalatorNotStepFree: return String(localized: "Escalator \(place) — you need step-free access.", bundle: bundle)
        case .stepsExceedLimit: return String(localized: "Steps \(place) — more than your limit.", bundle: bundle)
        case .entranceNotStepFree: return String(localized: "The entrance \(place) has steps — you need step-free access.", bundle: bundle)
        case .rampTooSteep: return String(localized: "The ramp \(place) is steeper than your limit.", bundle: bundle)
        case .widthBelowMinimum:
            if let limit { return String(localized: "The way \(place) is narrower than the \(limit) you need.", bundle: bundle) }
            return String(localized: "The way \(place) is narrower than you need.", bundle: bundle)
        case .elevatorOutOfService: return String(localized: "The elevator \(place) is reported out of service.", bundle: bundle)
        case .obstructionBlocksPassage: return String(localized: "Something blocks the way \(place).", bundle: bundle)
        case .surfaceIssue: return String(localized: "The surface \(place) does not match your settings.", bundle: bundle)
        case .reportConfirmedClosure: return String(localized: "A confirmed report says the way \(place) is closed.", bundle: bundle)
        case .connectionModeUnknown: return String(localized: "Nobody has recorded how the way \(place) is made.", bundle: bundle)
        default: return String(localized: "A condition \(place) does not match your needs.", bundle: bundle)
        }
    }

    // MARK: Journey preview

    static var previewTitle: String { String(localized: "Journey preview", bundle: bundle) }
    static var previous: String { String(localized: "Previous", bundle: bundle) }
    static var next: String { String(localized: "Next", bundle: bundle) }
    static var noPhoto: String { String(localized: "No photo for this stop", bundle: bundle) }

    // MARK: Navigation

    static var navigationTitle: String { String(localized: "Step-by-step", bundle: bundle) }
    static var arUnavailable: String {
        String(localized: "AR guidance needs an aligned venue map; use these steps.", bundle: bundle)
    }
    static var whereAreYou: String { String(localized: "Where are you now?", bundle: bundle) }
    static var whereAreYouHint: String {
        String(localized: "Pick the checkpoint you are at. The route start is selected by default.", bundle: bundle)
    }
    static var somewhereElse: String { String(localized: "Somewhere else in this place", bundle: bundle) }
    static var beginHere: String { String(localized: "Begin from here", bundle: bundle) }
    static func youAreAt(_ name: String) -> String { String(localized: "You are at \(name)", bundle: bundle) }
    static func nextInstruction(_ text: String) -> String { String(localized: "Next: \(text)", bundle: bundle) }
    static func imAt(_ name: String) -> String { String(localized: "I'm at \(name)", bundle: bundle) }
    static var notSure: String { String(localized: "I'm not sure where I am", bundle: bundle) }
    static var reportHere: String { String(localized: "Report a problem here", bundle: bundle) }
    static var pause: String { String(localized: "Pause", bundle: bundle) }
    static var resume: String { String(localized: "Resume", bundle: bundle) }
    static var paused: String { String(localized: "Paused — take your time. Resume when you're ready.", bundle: bundle) }
    static func arrived(_ name: String) -> String { String(localized: "You have arrived at \(name).", bundle: bundle) }
    static var endNavigation: String { String(localized: "End navigation", bundle: bundle) }
    static var vibrate: String { String(localized: "Vibrate when I move to the next stop", bundle: bundle) }
    static func offRoute(_ name: String) -> String {
        String(localized: "\(name) is not on this route.", bundle: bundle)
    }
    static var replanFromHere: String { String(localized: "Plan a new route from here", bundle: bundle) }
    static func advancedTo(_ name: String) -> String { String(localized: "Now at \(name)", bundle: bundle, comment: "VoiceOver announcement") }

    // MARK: Reports

    static var reportsTitle: String { String(localized: "Current conditions", bundle: bundle) }
    static var noReports: String { String(localized: "No current reports for this place.", bundle: bundle) }
    static var reportsExplanation: String {
        String(localized: "Reports are temporary conditions from visitors. Unconfirmed reports are alerts, not facts.", bundle: bundle)
    }
    static var includeClosed: String { String(localized: "Show recently closed reports", bundle: bundle) }
    static var reportsFailed: String { String(localized: "Couldn't refresh reports.", bundle: bundle) }
    static var testReport: String { String(localized: "Test report", bundle: bundle, comment: "Label on demo/rehearsal reports") }
    static var testReportAccessibility: String { String(localized: "Test report, not a real condition", bundle: bundle) }
    static var yourReport: String { String(localized: "Your report", bundle: bundle) }
    static func updated(_ time: String) -> String { String(localized: "Updated \(time)", bundle: bundle) }
    static func reportedAt(_ time: String) -> String { String(localized: "Reported \(time)", bundle: bundle) }
    static func confirmedAt(_ time: String) -> String { String(localized: "Confirmed \(time)", bundle: bundle) }
    static func resolvedAt(_ time: String) -> String { String(localized: "Resolved \(time)", bundle: bundle) }
    static func corroborations(_ count: Int) -> String {
        String(localized: "\(count) more people reported this", bundle: bundle)
    }
    static func note(_ text: String) -> String { String(localized: "Note: \(text)", bundle: bundle) }
    static var unknownLocation: String { String(localized: "Location not in the current map", bundle: bundle) }
    static func atPlace(_ name: String) -> String { String(localized: "At \(name)", bundle: bundle) }
    static func betweenPlaces(_ a: String, _ b: String) -> String { String(localized: "Between \(a) and \(b)", bundle: bundle) }

    static func state(_ state: BarrierReportState) -> String {
        switch state {
        case .reported: String(localized: "Unconfirmed report", bundle: bundle)
        case .confirmed: String(localized: "Confirmed", bundle: bundle)
        case .stale: String(localized: "Needs recheck — status unknown", bundle: bundle)
        case .resolved: String(localized: "Resolved", bundle: bundle)
        case .rejected: String(localized: "Rejected", bundle: bundle)
        case .unknown: String(localized: "Status unknown", bundle: bundle)
        }
    }

    static func category(_ category: BarrierReportCategory) -> String {
        switch category {
        case .elevatorOutOfService: String(localized: "Elevator out of service", bundle: bundle)
        case .blockedPath: String(localized: "Blocked path", bundle: bundle)
        case .closedEntrance: String(localized: "Closed entrance", bundle: bundle)
        case .closedDoor: String(localized: "Closed door", bundle: bundle)
        case .temporaryObstruction: String(localized: "Temporary obstruction", bundle: bundle)
        case .construction: String(localized: "Construction work", bundle: bundle)
        case .surfaceHazard: String(localized: "Surface hazard", bundle: bundle)
        case .other, .unknown: String(localized: "Other problem", bundle: bundle)
        }
    }

    static var confirm: String { String(localized: "Confirm", bundle: bundle) }
    static var resolve: String { String(localized: "Mark resolved", bundle: bundle) }
    static var reject: String { String(localized: "Reject", bundle: bundle) }
    static var reviewHint: String { String(localized: "You're a contributor: check on site before you confirm or resolve.", bundle: bundle) }
    static func reviewed(_ action: BarrierReportReviewAction) -> String {
        switch action {
        case .confirm: String(localized: "Report confirmed.", bundle: bundle)
        case .resolve: String(localized: "Report marked resolved.", bundle: bundle)
        case .reject: String(localized: "Report rejected.", bundle: bundle)
        }
    }

    // MARK: Report form

    static var formTitle: String { String(localized: "Report a problem", bundle: bundle) }
    static var whereHeading: String { String(localized: "Where", bundle: bundle) }
    static var whatHeading: String { String(localized: "What", bundle: bundle) }
    static var checkpointTarget: String { String(localized: "Checkpoint", bundle: bundle) }
    static var connectionTarget: String { String(localized: "Connection", bundle: bundle) }
    static var chooseTarget: String { String(localized: "Choose where", bundle: bundle) }
    static func connectionName(_ a: String, _ b: String, _ mode: String) -> String {
        String(localized: "\(a) → \(b) (\(mode))", bundle: bundle)
    }
    static var noteHeading: String { String(localized: "Note (optional)", bundle: bundle) }
    static var notePlaceholder: String { String(localized: "What did you see?", bundle: bundle) }
    static var privacyWarning: String {
        String(localized: "Don't include names, faces or other personal details.", bundle: bundle)
    }
    static func charactersLeft(_ count: Int) -> String { String(localized: "\(count) characters left", bundle: bundle) }
    static var isTestToggle: String { String(localized: "This is a test report", bundle: bundle) }
    static var isTestHint: String {
        String(localized: "Test reports are labelled and never treated as real conditions.", bundle: bundle)
    }
    static var send: String { String(localized: "Send report", bundle: bundle) }
    static var sending: String { String(localized: "Sending…", bundle: bundle) }
    static var sent: String {
        String(localized: "Thanks — your report was sent. It stays unconfirmed until a contributor checks it.", bundle: bundle)
    }
    static var duplicate: String {
        String(localized: "Someone already reported this. Your report was added to theirs.", bundle: bundle)
    }
    static var sendFailed: String { String(localized: "Couldn't send the report.", bundle: bundle) }
}
