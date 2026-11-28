import Domain
import Foundation

// Pure presentation logic of AccessPath: what each route status, assessment and step says. Views only lay these out,
// so the rules (never "safe", blocked path never as directions, alternative kept apart, stale ≠ resolved) are tested
// here without UI.

/// How an assessment row looks. Every style has a symbol *and* a text label (no colour-only meaning).
public enum AssessmentRowStyle: Hashable, Sendable {
    /// ✓ positive evidence for the user's setting.
    case verified
    /// ? not verified (no measurement, old evidence…).
    case notVerified
    /// ✕ does not match the user's needs (or a closure).
    case mismatch
    /// ⓘ worth knowing; does not change the route class.
    case note

    public init(_ state: RouteAssessmentState) {
        switch state {
        case .satisfied: self = .verified
        case .unverified: self = .notVerified
        case .conflict: self = .mismatch
        case .caveat, .unknown: self = .note
        }
    }

    public var symbol: String {
        switch self {
        case .verified: "checkmark.circle.fill"
        case .notVerified: "questionmark.circle"
        case .mismatch: "xmark.octagon.fill"
        case .note: "info.circle"
        }
    }

    /// Short glyph shown in front of the text (also read as the label by VoiceOver).
    public var glyph: String {
        switch self {
        case .verified: "✓"
        case .notVerified: "?"
        case .mismatch: "✕"
        case .note: "ⓘ"
        }
    }

    public var label: String { RouteText.rowStyleLabel(self) }
}

/// Tone of a route headline (drives the icon and colour; the headline text carries the meaning).
public enum RouteTone: Hashable, Sendable {
    case verified, unknowns, blocked, neutral
}

/// One assessment, ready to show.
public struct AssessmentDisplay: Hashable, Sendable, Identifiable {
    public var id: String
    public var style: AssessmentRowStyle
    public var text: String
    /// Severity and unknown detail, e.g. "must have · no measurement".
    public var secondary: String?

    /// Full sentence for VoiceOver: "Not verified: Clear width not measured, must have".
    public var accessibilityLabel: String {
        [style.label + ": " + text, secondary].compactMap { $0 }.joined(separator: ", ")
    }
}

/// One stop of a route, ready to show (from `route` or `alternative` — never from `blockedPath`).
public struct StepDisplay: Hashable, Sendable, Identifiable {
    public var position: Int
    public var checkpointID: UUID
    public var name: String
    public var floorLabel: String?
    /// How you get here from the previous stop; nil for the start.
    public var mode: ConnectionMode?
    public var connectionID: UUID?
    /// "Start at …" or "Take the elevator to …" (mode + checkpoint name only; length only when recorded).
    public var instruction: String
    public var assessments: [AssessmentDisplay]
    public var tourStop: RouteTourStop?

    public var id: Int { position }
}

public enum RoutePresentation {
    // MARK: Headline

    public static func headline(_ status: RouteStatus) -> String { RouteText.headline(status) }

    public static func tone(_ status: RouteStatus) -> RouteTone {
        switch status {
        case .verifiedRoute: .verified
        case .routeWithUnknowns: .unknowns
        case .noCompatibleRoute: .blocked
        case .notConnected, .sameCheckpoint, .unknown: .neutral
        }
    }

    public static func toneSymbol(_ tone: RouteTone) -> String {
        switch tone {
        case .verified: "checkmark.seal"
        case .unknowns: "questionmark.diamond"
        case .blocked: "xmark.octagon"
        case .neutral: "point.topleft.down.to.point.bottomright.curvepath"
        }
    }

    /// Second line under the headline.
    public static func subline(_ result: RouteResult) -> String? {
        switch result.status {
        case .verifiedRoute: RouteText.verifiedSubline
        case .routeWithUnknowns: result.route.map { RouteText.unknownCount(max($0.unknownCount, 1)) }
        case .notConnected: RouteText.notConnectedSubline
        default: nil
        }
    }

    // MARK: Constraints

    /// "Using: step-free, clear width 80 cm — your settings".
    public static func constraintsLine(_ constraints: [RouteAppliedConstraint]) -> String {
        let parts = constraints.compactMap(constraintText)
        return parts.isEmpty ? RouteText.noConstraints : RouteText.using(parts)
    }

    static func constraintText(_ c: RouteAppliedConstraint) -> String? {
        switch c.factor {
        case .steps:
            guard let limit = c.limit else { return nil }
            return limit == 0 ? RouteText.stepFree : RouteText.maxSteps(Int(limit))
        case .clearWidth: return c.limit.map { RouteText.clearWidth(format($0, unit: .cm)) }
        case .rampSlope: return c.limit.map { RouteText.rampSlope(format($0, unit: .percent)) }
        case .obstruction: return RouteText.noObstructions
        case .surface: return RouteText.evenSurfaces
        default: return nil
        }
    }

    /// "90 cm", "8%", "3".
    public static func format(_ value: Double, unit: RouteUnit?) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...1)))
        switch unit {
        case .cm: return "\(number) cm"
        case .percent: return "\(number)%"
        default: return number
        }
    }

    // MARK: Assessments

    public static func assessment(_ a: RouteAssessment, index: Int = 0) -> AssessmentDisplay {
        let value: String? = switch a.value {
        case .number(let n): format(n, unit: a.unit)
        case .text(let s): s
        case nil: nil
        }
        let limit = a.limit.map { format($0, unit: a.unit) }
        let secondary = [RouteText.severity(a.severity), a.detail.flatMap(RouteText.detail)].compactMap { $0 }
        return AssessmentDisplay(
            id: "\(a.subjectID.uuidString)|\(a.factor.rawValue)|\(a.reason.rawValue)|\(index)",
            style: AssessmentRowStyle(a.state),
            text: RouteText.assessment(a.reason, value: value, limit: limit),
            secondary: secondary.isEmpty ? nil : secondary.joined(separator: " · ")
        )
    }

    // MARK: Steps

    /// Name of a checkpoint: from the route response, else from the graph, else a placeholder.
    static func name(_ id: UUID, result: RouteResult, graph: IndoorGraph?) -> String {
        result.checkpoint(id)?.name ?? graph?.node(id)?.name ?? RouteText.unknownLocation
    }

    public static func instruction(mode: ConnectionMode?, to name: String, lengthM: Double?) -> String {
        guard let mode else { return RouteText.startAt(name) }
        let base = RouteText.instruction(mode, to: name)
        guard let lengthM else { return base }
        return base + " · " + RouteText.recordedLength(format(lengthM, unit: nil) + " m")
    }

    /// The stops of a plan (the main route or the separate alternative).
    public static func steps(_ plan: RoutePlan, result: RouteResult, graph: IndoorGraph?) -> [StepDisplay] {
        plan.steps.map { step in
            let ref = result.checkpoint(step.checkpointID)
            let node = graph?.node(step.checkpointID)
            let name = ref?.name ?? node?.name ?? RouteText.unknownLocation
            let length = step.via.flatMap { graph?.edge($0.connectionID)?.lengthM }
            return StepDisplay(
                position: step.position, checkpointID: step.checkpointID, name: name,
                floorLabel: ref?.floorLabel ?? node?.floorLabel, mode: step.via?.mode, connectionID: step.via?.connectionID,
                instruction: instruction(mode: step.via?.mode, to: name, lengthM: length),
                assessments: step.assessments.enumerated().map { assessment($1, index: $0) },
                tourStop: ref?.tourStop
            )
        }
    }

    // MARK: Blockers (explanation only)

    /// Plain-words reasons why no route matches, e.g. "Stairs between A and B — you need step-free access.".
    public static func blockerSentences(_ result: RouteResult, graph: IndoorGraph?) -> [String] {
        var seen = Set<String>()
        return result.blockers.compactMap { blocker in
            let place: String
            switch blocker.subject {
            case .checkpoint: place = RouteText.at(name(blocker.subjectID, result: result, graph: graph))
            default:
                if let edge = graph?.edge(blocker.subjectID) {
                    place = RouteText.between(name(edge.fromCheckpointID, result: result, graph: graph),
                                              name(edge.toCheckpointID, result: result, graph: graph))
                } else {
                    place = RouteText.somewhere
                }
            }
            let sentence = RouteText.blocker(blocker.reason, place: place, limit: blocker.limit.map { format($0, unit: blocker.unit) })
            return seen.insert(sentence).inserted ? sentence : nil
        }
    }

    /// Names along the blocked path — shown greyed as an explanation, never as instructions.
    public static func blockedPathNames(_ result: RouteResult, graph: IndoorGraph?) -> [String] {
        guard result.status == .noCompatibleRoute else { return [] }
        return (result.blockedPath ?? []).map { name($0, result: result, graph: graph) }
    }

    /// The stops the user is told to follow. Only `route` produces instructions: with `noCompatibleRoute` /
    /// `notConnected` there are none, even when `blockedPath` is present.
    public static func instructionSteps(_ result: RouteResult, graph: IndoorGraph?) -> [StepDisplay] {
        switch result.status {
        case .verifiedRoute, .routeWithUnknowns:
            return result.route.map { steps($0, result: result, graph: graph) } ?? []
        default:
            return []
        }
    }

    /// The separate alternative (only with `verifiedRoute`); never merged into `instructionSteps`.
    public static func alternativeSteps(_ result: RouteResult, graph: IndoorGraph?) -> [StepDisplay]? {
        guard result.status == .verifiedRoute, let alternative = result.alternative else { return nil }
        return steps(alternative, result: result, graph: graph)
    }

    // MARK: Reports

    public static func stateText(_ state: BarrierReportState) -> String { RouteText.state(state) }

    public static func stateSymbol(_ state: BarrierReportState) -> String {
        switch state {
        case .reported: "exclamationmark.bubble"
        case .confirmed: "exclamationmark.triangle.fill"
        case .stale: "clock.badge.questionmark"
        case .resolved: "checkmark.circle"
        case .rejected: "xmark.circle"
        case .unknown: "questionmark.circle"
        }
    }

    /// "At Lobby" / "Between Lobby and Lift" / "Location not in the current map".
    public static func location(_ report: BarrierReport, graph: IndoorGraph?) -> String {
        if let id = report.checkpointID {
            return graph?.node(id).map { RouteText.atPlace($0.name) } ?? RouteText.unknownLocation
        }
        if let id = report.connectionID, let edge = graph?.edge(id),
           let a = graph?.node(edge.fromCheckpointID), let b = graph?.node(edge.toCheckpointID) {
            return RouteText.betweenPlaces(a.name, b.name)
        }
        return RouteText.unknownLocation
    }
}
