import Domain
import Foundation

/// Manual, text-first navigation along a planned route (P0 — no AR, no positioning). The user says where they are;
/// the session only moves when they confirm "I'm at …".
public struct RouteNavigation: Hashable, Sendable {
    public enum Phase: Hashable, Sendable {
        /// Choosing the checkpoint the user is at (start, or after "I'm not sure where I am").
        case locating
        case guiding
        case arrived
    }

    public let steps: [StepDisplay]
    public private(set) var index: Int = 0
    public private(set) var phase: Phase = .locating
    public private(set) var isPaused = false

    public init(steps: [StepDisplay]) {
        self.steps = steps
    }

    /// The route start: the default choice in the "Where are you now?" picker.
    public var defaultStartID: UUID? { steps.first?.checkpointID }

    public var current: StepDisplay? { steps.indices.contains(index) ? steps[index] : nil }
    public var next: StepDisplay? { steps.indices.contains(index + 1) ? steps[index + 1] : nil }

    /// "Next: Take the elevator to FX Lift (-1)".
    public var nextInstruction: String? { next.map { RouteText.nextInstruction($0.instruction) } }

    /// Starts (or restarts) from a checkpoint of the route. Returns false when it is not on the route — the caller
    /// then offers to plan a new route from there.
    @discardableResult
    public mutating func begin(at checkpointID: UUID) -> Bool {
        // The last occurrence: a route never revisits a checkpoint, but be safe.
        guard let position = steps.lastIndex(where: { $0.checkpointID == checkpointID }) else { return false }
        index = position
        isPaused = false
        phase = position == steps.count - 1 ? .arrived : .guiding
        return true
    }

    /// "I'm at <next checkpoint>". No-op while paused, locating or arrived. Returns whether it moved.
    @discardableResult
    public mutating func advance() -> Bool {
        guard phase == .guiding, !isPaused, index + 1 < steps.count else { return false }
        index += 1
        if index == steps.count - 1 { phase = .arrived }
        return true
    }

    /// "I'm not sure where I am": back to the checkpoint picker (the position is kept as the suggestion).
    public mutating func relocate() {
        phase = .locating
        isPaused = false
    }

    public mutating func pause() { if phase == .guiding { isPaused = true } }
    public mutating func resume() { isPaused = false }

    /// Back to the start of the route, in the picker.
    public mutating func reset() {
        index = 0
        isPaused = false
        phase = .locating
    }
}
