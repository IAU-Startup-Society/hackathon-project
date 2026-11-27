import Foundation

/// Why an observed passage stops. Shared by the image-space and the metric analysis.
public enum PassageEnd: String, Sendable, Hashable, CaseIterable {
    /// The floor is not seen any further (horizon, wall, out of the camera's view). Not a barrier — just not observed.
    case notObservedFurther
    /// An object stands in the way.
    case obstacle
    case person
    /// Stairs: not step-free.
    case levelChange
    /// A doorway: its width and whether it is open are unknown.
    case doorway
    /// The observed floor becomes narrower than the analysis width (metric analysis only).
    case narrowing
    /// The analysis range limit (metric analysis only).
    case rangeLimit
}

/// A **non-metric** candidate passage in upright-normalised image space: the band of near floor straight ahead of the
/// camera, followed upwards while it stays connected. It has no width or distance in metres and is never shown as a
/// direction to travel — only as "floor seen ahead".
public struct ImagePassage: Sendable, Equatable {
    /// Left and right boundary, bottom → top (same count).
    public var left: [UprightPoint]
    public var right: [UprightPoint]
    public var end: PassageEnd
    /// Upright y where the passage stops (0 = top of the image).
    public var topY: Double
    /// Image x range of the blocking class at the end (for associating an object), if any.
    public var endSpan: ClosedRange<Double>?

    /// Closed outline (left up, right down) for drawing.
    public var outline: [UprightPoint] { left + right.reversed() }
    /// Vertical extent as a share of the image height.
    public var extent: Double { (left.first?.y ?? topY) - topY }
}

public enum ImagePassageResult: Sendable, Equatable {
    case passage(ImagePassage)
    /// Too little connected floor at the bottom of the image to say anything.
    case insufficientFloor
}

/// Finds the image-space band of connected floor ahead (docs/path-first/04 §3). Pure and deterministic.
public struct ImagePassageAnalyzer: Sendable {
    /// The starting run must be at least this share of the image width.
    public var minStartWidth = 0.12
    /// Passages shorter than this share of the image height are reported as insufficient.
    public var minExtent = 0.08
    /// A run may widen by at most this many cells per row on each side (keeps the band on the way ahead instead of
    /// spreading across a whole room in perspective).
    public var maxGrowthPerRow = 1
    /// A doorway cell within this many cells of the run ends the passage.
    public var doorwayGuard = 2
    /// Where the person is: the run must contain or be near this image x at the bottom.
    public var viewCenterX = 0.5
    /// The followed run must keep overlapping this central band of the image (the way ahead of the camera): floor
    /// that only continues far to one side is not "ahead".
    public var centralBand: ClosedRange<Double> = 0.4...0.6

    public init() {}

    public func analyze(_ g: GroundClassGrid) -> ImagePassageResult {
        let cols = g.cols, rows = g.rows
        guard rows > 4 else { return .insufficientFloor }
        // 1. Starting run: on the lowest rows, the connected-floor run nearest the view centre.
        var start: (row: Int, a: Int, b: Int)?
        let centre = Int(viewCenterX * Double(cols))
        for r in stride(from: rows - 1, through: max(0, rows - 1 - rows / 6), by: -1) {
            let runs = Self.runs(in: r, g)
            if let run = runs.min(by: { Self.distance($0, centre) < Self.distance($1, centre) }),
               Self.distance(run, centre) <= cols / 4,
               Double(run.b - run.a + 1) >= minStartWidth * Double(cols) {
                start = (r, run.a, run.b)
                break
            }
        }
        guard let s = start else { return .insufficientFloor }

        // 2. Follow it upwards.
        var a = s.a, b = s.b
        var left: [UprightPoint] = [], right: [UprightPoint] = []
        func record(_ r: Int) {
            left.append(UprightPoint(Double(a) / Double(cols), Double(r + 1) / Double(rows)))
            right.append(UprightPoint(Double(b + 1) / Double(cols), Double(r + 1) / Double(rows)))
        }
        record(s.row)
        var end = PassageEnd.notObservedFurther
        var endSpan: ClosedRange<Double>?
        var topRow = s.row
        var r = s.row - 1
        while r >= 0 {
            // Doorway next to (or inside) the run: stop before it.
            if let d = (max(0, a - doorwayGuard)...min(cols - 1, b + doorwayGuard)).first(where: { g.at($0, r) == .doorway }) {
                end = .doorway
                endSpan = Double(d) / Double(cols)...Double(d + 1) / Double(cols)
                break
            }
            let ca = Int(centralBand.lowerBound * Double(cols)), cb = Int(centralBand.upperBound * Double(cols)) - 1
            let candidates = Self.runs(in: r, g).filter { $0.b >= a && $0.a <= b && $0.b >= ca && $0.a <= cb }
            guard let next = candidates.max(by: { Self.overlap($0, a, b) < Self.overlap($1, a, b) }) else {
                // Blocked: name the class straight above the run's middle (or the most common one across it).
                let mid = max(a, min(b, (ca + cb) / 2))
                var counts: [GroundClass: Int] = [:]
                for c in a...b { counts[g.at(c, r), default: 0] += 1 }
                let blocker = counts[g.at(mid, r)] != nil && g.at(mid, r) != .floor ? g.at(mid, r) : (counts.max { $0.value < $1.value }?.key ?? .background)
                end = Self.end(for: blocker)
                endSpan = Double(a) / Double(cols)...Double(b + 1) / Double(cols)
                break
            }
            a = max(next.a, a - maxGrowthPerRow)
            b = min(next.b, b + maxGrowthPerRow)
            if b - a < 1 {
                end = Self.end(for: g.at((a + b) / 2, r) == .floor ? g.at(max(0, a - 1), r) : g.at((a + b) / 2, r))
                endSpan = Double(a) / Double(cols)...Double(b + 1) / Double(cols)
                break
            }
            topRow = r
            if (s.row - r) % 2 == 0 { record(r) }
            r -= 1
        }
        if left.last?.y != Double(topRow) / Double(rows) {
            left.append(UprightPoint(Double(a) / Double(cols), Double(topRow) / Double(rows)))
            right.append(UprightPoint(Double(b + 1) / Double(cols), Double(topRow) / Double(rows)))
        }
        let passage = ImagePassage(left: left, right: right, end: end, topY: Double(topRow) / Double(rows), endSpan: endSpan)
        return passage.extent >= minExtent ? .passage(passage) : .insufficientFloor
    }

    static func end(for blocker: GroundClass) -> PassageEnd {
        switch blocker {
        case .obstacle: .obstacle
        case .person: .person
        case .levelChange: .levelChange
        case .doorway: .doorway
        case .background, .floor: .notObservedFurther
        }
    }

    /// Runs of connected floor in row `r`.
    static func runs(in r: Int, _ g: GroundClassGrid) -> [(a: Int, b: Int)] {
        var out: [(Int, Int)] = []
        var c = 0
        while c < g.cols {
            if g.isConnectedFloor(c, r) {
                let a = c
                while c + 1 < g.cols, g.isConnectedFloor(c + 1, r) { c += 1 }
                out.append((a, c))
            }
            c += 1
        }
        return out
    }

    static func distance(_ run: (a: Int, b: Int), _ x: Int) -> Int { x < run.a ? run.a - x : (x > run.b ? x - run.b : 0) }
    static func overlap(_ run: (a: Int, b: Int), _ a: Int, _ b: Int) -> Int { max(0, min(run.b, b) - max(run.a, a) + 1) }
}
