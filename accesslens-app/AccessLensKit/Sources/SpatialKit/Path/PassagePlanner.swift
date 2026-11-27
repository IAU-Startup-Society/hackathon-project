import Foundation
import simd

/// A locally observed **candidate** passage on the floor (session-local metric world space). It is never a verified
/// route: widths are camera estimates, the start is where the camera first sees floor, and it stops where the
/// evidence stops. See docs/path-first/05-mobility-and-routing.md §2.
public struct CandidatePassage: Sendable, Equatable {
    /// Centre line on the floor (world metres, y = floor height), nearest point first.
    public var points: [SIMD3<Float>]
    /// Half of the observed free width at each point (camera estimate), capped for drawing.
    public var halfWidths: [Float]
    /// Forward distance (heading frame) where the floor is first observed, and where the passage stops.
    public var startForwardM: Double
    public var endForwardM: Double
    public var end: PassageEnd
    /// Where the passage stops (world), for associating the object that ends it.
    public var endPoint: SIMD3<Float>
    /// The narrowest observed free width along the passage (camera estimate, not a measurement), metres.
    public var narrowestEstimateM: Double
    /// The passage bends to one side of straight ahead (around something) by more than half a metre.
    public var bend: Bend
    public var support: FloorSupport

    public enum Bend: String, Sendable { case none, left, right }

    public var lengthM: Double { max(0, endForwardM - startForwardM) }
}

/// Result of local passage planning — explicit about missing evidence.
public enum PassageAssessment: Sendable, Equatable {
    /// An observed candidate passage at least `minUsefulLength` long.
    case candidate(CandidatePassage)
    /// Floor is observed ahead but the way is stopped almost immediately (reason and where).
    case blocked(PassageEnd, atForwardM: Double, CandidatePassage?)
    /// No floor wide enough for the analysis width is observed near the person.
    case noObservedStart
    /// No metric floor (no plane, tracking limited): only the image-space band can be shown.
    case imageOnly(ImagePassageResult)
    /// Nothing to say yet (starting, paused, camera pointed away from the floor).
    case unavailable

    public var passage: CandidatePassage? {
        switch self {
        case .candidate(let p): p
        case .blocked(_, _, let p): p
        default: nil
        }
    }
}

/// Plans a bounded local candidate passage over the session ground grid (docs/path-first/05 §2). Pure; cheap
/// (a ~65×61 raster). Unknown cells are never traversed; obstacles and unknown space are inflated by the analysis
/// half-width + margin, so a point-sized path cannot slip between two chairs.
public struct PassagePlanner: Sendable {
    public var cell: Float = 0.1
    public var forwardRange: ClosedRange<Float> = -0.5...6.0
    public var lateralHalf: Float = 3.0
    /// Extra margin on each side of the analysis width (a configurable analysis value, not a safety standard).
    public var marginM: Float = 0.1
    /// Where to look for the first observed floor: forward up to `startSearchM`, within `startLateralM` of centre.
    public var startSearchM: Float = 3.0
    public var startLateralM: Float = 0.5
    /// Shorter candidates are reported as `.blocked`.
    public var minUsefulLength: Double = 0.6
    /// Penalty per metre of lateral offset when choosing how far ahead to go (prefers the way ahead).
    public var lateralPenalty: Float = 0.6

    public init() {}

    /// - Parameters:
    ///   - analysisWidthM: the person's own clear width, or the labelled analysis default.
    public func plan(grid: GroundGrid, cameraTransform: simd_float4x4, now: TimeInterval, analysisWidthM: Double) -> PassageAssessment {
        guard let floorY = grid.floorY, let support = grid.support else { return .unavailable }
        guard let heading = HeadingFrame(cameraTransform: cameraTransform) else { return .unavailable }
        let nf = Int(((forwardRange.upperBound - forwardRange.lowerBound) / cell).rounded()) + 1
        let nl = Int((2 * lateralHalf / cell).rounded()) + 1
        // Raster cells are sampled at their centres (never on a world-grid cell boundary).
        func world(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let f = forwardRange.lowerBound + (Float(i) + 0.5) * cell
            let l = -lateralHalf + (Float(j) + 0.5) * cell
            let p = heading.origin + heading.forward * f + heading.right * l
            return SIMD3(p.x, floorY, p.z)
        }
        func fwd(_ i: Int) -> Float { forwardRange.lowerBound + (Float(i) + 0.5) * cell }
        func lat(_ j: Int) -> Float { -lateralHalf + (Float(j) + 0.5) * cell }

        // 1. Raster of evidence in the heading frame.
        var state = [GroundCellState](repeating: .unknown, count: nf * nl)
        var anyFloor = false
        for i in 0..<nf {
            for j in 0..<nl {
                let w = world(i, j)
                let s = grid.state(x: w.x, z: w.z, now: now)
                state[i * nl + j] = s
                if s == .observedFloor { anyFloor = true }
            }
        }
        guard anyFloor else { return .noObservedStart }

        // 2. Clearance. Hard evidence (objects, walls, stairs, doorways) is inflated in every direction. Unknown space
        //    limits the width only sideways: the observed width must be there, but unobserved floor behind the
        //    first observed row or beyond the last one is not an obstacle — the passage simply starts/stops there.
        let hard = Self.distanceTransform(nf: nf, nl: nl) { state[$0] != .observedFloor && state[$0] != .unknown }
        let lateralFree = Self.lateralRun(nf: nf, nl: nl) { state[$0] == .observedFloor }
        let clearance = (0..<(nf * nl)).map { min(hard[$0], lateralFree[$0]) }
        let half = Float(analysisWidthM) / 2 + marginM
        let need = half / cell
        let feasible = (0..<(nf * nl)).map { state[$0] == .observedFloor && hard[$0] >= need && lateralFree[$0] >= need }

        // 3. Start: the first observed floor straight ahead; feasible cells only within a short window after it, so
        //    a passage never "starts" on the far side of something that stands right in front of the person.
        let centreCols = (0..<nl).filter { abs(lat($0)) <= startLateralM }
        guard let firstRow = (0..<nf).first(where: { i in fwd(i) >= 0 && fwd(i) <= startSearchM && centreCols.contains { state[i * nl + $0] == .observedFloor } }) else {
            return .noObservedStart
        }
        var starts: [Int] = []
        let window = firstRow...min(nf - 1, firstRow + Int((0.5 / cell).rounded()))
        for i in window {
            for j in centreCols where feasible[i * nl + j] { starts.append(i * nl + j) }
            if !starts.isEmpty { break }
        }
        guard !starts.isEmpty else {
            // Floor is seen but nothing near the centre is wide enough: say what is in the way if we can.
            let rows = Array(firstRow...min(nf - 1, firstRow + Int(((0.5 + half) / cell).rounded()) + 2))
            if let reason = Self.nearestBlocker(state: state, nf: nf, nl: nl, rows: rows, cols: centreCols) {
                return .blocked(reason.end, atForwardM: Double(fwd(reason.index / nl)), nil)
            }
            return .blocked(.narrowing, atForwardM: Double(fwd(firstRow)), nil)
        }

        // 4. Dijkstra over feasible cells (8-connected, no corner cutting).
        var dist = [Float](repeating: .infinity, count: nf * nl)
        var prev = [Int](repeating: -1, count: nf * nl)
        var heap = MinHeap()
        for s in starts { dist[s] = 0; heap.push(0, s) }
        let moves: [(Int, Int, Float)] = [(1, 0, 1), (-1, 0, 1), (0, 1, 1), (0, -1, 1), (1, 1, 1.414), (1, -1, 1.414), (-1, 1, 1.414), (-1, -1, 1.414)]
        while let (d, u) = heap.pop() {
            guard d <= dist[u] else { continue }
            let i = u / nl, j = u % nl
            for (di, dj, len) in moves {
                let ni = i + di, nj = j + dj
                guard ni >= 0, nj >= 0, ni < nf, nj < nl else { continue }
                let v = ni * nl + nj
                guard feasible[v] else { continue }
                if di != 0 && dj != 0 && !(feasible[i * nl + nj] && feasible[ni * nl + j]) { continue }
                let nd = d + len * (1 + 0.15 * abs(lat(nj)))
                if nd < dist[v] { dist[v] = nd; prev[v] = u; heap.push(nd, v) }
            }
        }
        // 5. Goal: the reachable cell furthest ahead (with a penalty for drifting sideways).
        var goal = starts[0]
        var best = -Float.infinity
        for v in 0..<(nf * nl) where dist[v].isFinite {
            let score = fwd(v / nl) - lateralPenalty * abs(lat(v % nl))
            if score > best { best = score; goal = v }
        }
        var cells: [Int] = []
        var c = goal
        while c >= 0 { cells.append(c); c = prev[c] }
        cells.reverse()
        cells = Self.smooth(cells, nl: nl) { feasible[$0] }

        // 6. Why it stops: look just beyond the goal along the way it was heading.
        let gi = goal / nl, gj = goal % nl
        let end: PassageEnd
        if fwd(gi) >= forwardRange.upperBound - 2 * cell {
            end = .rangeLimit
        } else {
            end = Self.endReason(state: state, feasible: feasible, nf: nf, nl: nl, i: gi, j: gj, lookahead: Int(need.rounded(.up)) + 3)
        }
        let points = cells.map { world($0 / nl, $0 % nl) }
        let halfWidths = cells.map { min(1.2, max(half, clearance[$0] * cell)) - marginM }
        let narrowest = cells.map { Double(clearance[$0] * cell * 2) }.min() ?? 0
        let maxOffset = cells.map { lat($0 % nl) }.max { abs($0) < abs($1) } ?? 0
        let bend: CandidatePassage.Bend = abs(maxOffset) < 0.5 ? .none : (maxOffset < 0 ? .left : .right)
        let passage = CandidatePassage(
            points: points, halfWidths: halfWidths, startForwardM: Double(fwd(cells.first! / nl)), endForwardM: Double(fwd(gi)),
            end: end, endPoint: world(min(nf - 1, gi + 2), gj), narrowestEstimateM: narrowest, bend: bend, support: support
        )
        if passage.lengthM < minUsefulLength, end != .notObservedFurther, end != .rangeLimit {
            return .blocked(end, atForwardM: passage.endForwardM, passage)
        }
        return .candidate(passage)
    }

    // MARK: Helpers (internal for tests)

    /// Two-pass 3-4 chamfer distance (in cells) to the nearest cell where `blocked` is true. Raster borders count as
    /// blocked (nothing is known beyond them).
    static func distanceTransform(nf: Int, nl: Int, blocked: (Int) -> Bool) -> [Float] {
        let inf: Float = 1e6
        var d = [Float](repeating: inf, count: nf * nl)
        for k in 0..<(nf * nl) where blocked(k) { d[k] = 0 }
        func at(_ i: Int, _ j: Int) -> Float { (i < 0 || j < 0 || i >= nf || j >= nl) ? 0 : d[i * nl + j] }
        for i in 0..<nf {
            for j in 0..<nl {
                var v = d[i * nl + j]
                v = min(v, at(i - 1, j) + 1, at(i, j - 1) + 1, at(i - 1, j - 1) + 1.4142, at(i - 1, j + 1) + 1.4142)
                d[i * nl + j] = v
            }
        }
        for i in stride(from: nf - 1, through: 0, by: -1) {
            for j in stride(from: nl - 1, through: 0, by: -1) {
                var v = d[i * nl + j]
                v = min(v, at(i + 1, j) + 1, at(i, j + 1) + 1, at(i + 1, j + 1) + 1.4142, at(i + 1, j - 1) + 1.4142)
                d[i * nl + j] = v
            }
        }
        return d
    }

    /// Removes intermediate cells while the straight segment between kept cells stays on feasible cells (checked
    /// cell by cell — smoothing can never cut a corner through an obstacle or unknown space).
    static func smooth(_ cells: [Int], nl: Int, feasible: (Int) -> Bool) -> [Int] {
        guard cells.count > 2 else { return cells }
        var out = [cells[0]]
        var anchor = 0
        var k = 2
        while k < cells.count {
            if !lineFeasible(cells[anchor], cells[k], nl: nl, feasible: feasible) {
                out.append(cells[k - 1])
                anchor = k - 1
            }
            k += 1
        }
        out.append(cells.last!)
        // Densify so the drawn ribbon follows the floor (one point per ~2 cells).
        var dense: [Int] = [out[0]]
        for (a, b) in zip(out, out.dropFirst()) {
            let ai = a / nl, aj = a % nl, bi = b / nl, bj = b % nl
            let n = max(abs(bi - ai), abs(bj - aj))
            if n > 2 {
                for s in stride(from: 2, to: n, by: 2) {
                    let t = Double(s) / Double(n)
                    dense.append(Int((Double(ai) + t * Double(bi - ai)).rounded()) * nl + Int((Double(aj) + t * Double(bj - aj)).rounded()))
                }
            }
            dense.append(b)
        }
        return dense
    }

    static func lineFeasible(_ a: Int, _ b: Int, nl: Int, feasible: (Int) -> Bool) -> Bool {
        let ai = a / nl, aj = a % nl, bi = b / nl, bj = b % nl
        let n = max(abs(bi - ai), abs(bj - aj)) * 2
        guard n > 0 else { return true }
        for s in 0...n {
            let t = Double(s) / Double(n)
            let i = Int((Double(ai) + t * Double(bi - ai)).rounded()), j = Int((Double(aj) + t * Double(bj - aj)).rounded())
            if !feasible(i * nl + j) { return false }
        }
        return true
    }

    /// Why the way stops after cell (i, j): the first hard evidence within `lookahead` rows ahead (±0.4 m), else
    /// unknown floor (not observed further), else observed floor that is too narrow.
    static func endReason(state: [GroundCellState], feasible: [Bool], nf: Int, nl: Int, i: Int, j: Int, lookahead: Int) -> PassageEnd {
        for di in 1...max(1, lookahead) {
            let ii = i + di
            guard ii < nf else { break }
            for dj in -4...4 {
                let jj = j + dj
                guard jj >= 0, jj < nl else { continue }
                switch state[ii * nl + jj] {
                case .levelChange: return .levelChange
                case .doorway: return .doorway
                case .occupied: return .obstacle
                default: continue
                }
            }
        }
        guard i + 1 < nf else { return .rangeLimit }
        return state[(i + 1) * nl + j] == .unknown ? .notObservedFurther : .narrowing
    }

    /// For each cell, the run of `inside` cells through it along its row, as the distance (in cells) to the nearest
    /// end of that run on either side (0 when the cell itself is outside).
    static func lateralRun(nf: Int, nl: Int, inside: (Int) -> Bool) -> [Float] {
        var out = [Float](repeating: 0, count: nf * nl)
        for i in 0..<nf {
            var left = [Float](repeating: 0, count: nl)
            var run: Float = 0
            for j in 0..<nl { run = inside(i * nl + j) ? run + 1 : 0; left[j] = run }
            run = 0
            for j in stride(from: nl - 1, through: 0, by: -1) {
                run = inside(i * nl + j) ? run + 1 : 0
                out[i * nl + j] = min(left[j], run) - (run > 0 ? 0.5 : 0)
            }
        }
        return out
    }

    static func nearestBlocker(state: [GroundCellState], nf: Int, nl: Int, rows: [Int], cols: [Int]) -> (end: PassageEnd, index: Int)? {
        for i in rows {
            for j in cols {
                switch state[i * nl + j] {
                case .levelChange: return (.levelChange, i * nl + j)
                case .doorway: return (.doorway, i * nl + j)
                case .occupied: return (.obstacle, i * nl + j)
                default: continue
                }
            }
        }
        return nil
    }
}

/// Tiny binary min-heap for Dijkstra.
struct MinHeap {
    private var items: [(Float, Int)] = []
    mutating func push(_ k: Float, _ v: Int) {
        items.append((k, v))
        var c = items.count - 1
        while c > 0 {
            let p = (c - 1) / 2
            if items[p].0 <= items[c].0 { break }
            items.swapAt(p, c)
            c = p
        }
    }

    mutating func pop() -> (Float, Int)? {
        guard !items.isEmpty else { return nil }
        let top = items[0]
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var p = 0
            while true {
                let l = 2 * p + 1, r = l + 1
                var m = p
                if l < items.count, items[l].0 < items[m].0 { m = l }
                if r < items.count, items[r].0 < items[m].0 { m = r }
                if m == p { break }
                items.swapAt(p, m)
                p = m
            }
        }
        return top
    }
}
