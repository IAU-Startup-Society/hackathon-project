import Foundation

// AccessLens 3.0 — path first (docs/path-first/04-perception-and-spatial-architecture.md).
//
// The live segmentation map is reduced to a coarse **ground class grid** in upright-normalised image space. Only the
// floor region connected to the bottom of the image (where the person is) is treated as observed ground: floor seen
// elsewhere (through a glass door, on the far side of a desk row) is not connected evidence and is ignored.
// Floor pixels are evidence that ground was *seen*, never evidence that it is passable for someone.

/// What a cell of the downsampled segmentation is, for passage analysis.
public enum GroundClass: UInt8, Sendable, Hashable {
    /// Wall, ceiling, window, sky… or an unlabelled slot. Never ground.
    case background = 0
    /// Floor, rug, pavement… (the model's walkable labels).
    case floor
    /// Furniture, bags, unknown objects: something standing on the floor.
    case obstacle
    case person
    /// Stairs: a level change. Never part of a passage in this app.
    case levelChange
    /// Door (a COCO *stuff* class: frames, glass and the opening are one region). A doorway's width and state are
    /// unknown, so a passage never continues through it.
    case doorway
}

/// Coarse class grid over the upright image (row-major, top row first). Cell `(c, r)` covers upright-normalised
/// `[c/cols, (c+1)/cols] × [r/rows, (r+1)/rows]`.
public struct GroundClassGrid: Sendable, Equatable {
    public let cols: Int
    public let rows: Int
    public let cells: [GroundClass]
    /// Cells of the floor region connected to the bottom band of the image (the near floor).
    public let connectedFloor: [Bool]

    public init(cols: Int, rows: Int, cells: [GroundClass]) {
        precondition(cells.count == cols * rows, "ground grid size mismatch")
        self.cols = cols
        self.rows = rows
        self.cells = cells
        connectedFloor = Self.bottomConnectedFloor(cols: cols, rows: rows, cells: cells)
    }

    /// Samples the segmentation map at `targetCols` columns (rows keep the map's aspect). Each cell takes the class of
    /// the majority of a 3×3 sample pattern inside it (cheap and robust to single-pixel noise).
    public init(map: SegmentationMap, labelMap: SegmentationLabelMap, targetCols: Int = 112) {
        let cols = max(8, min(targetCols, map.width))
        let rows = max(8, Int((Double(map.height) * Double(cols) / Double(map.width)).rounded()))
        var roleCache: [UInt16: GroundClass] = [:]
        func cls(_ label: UInt16) -> GroundClass {
            if let c = roleCache[label] { return c }
            let c: GroundClass = switch labelMap.role(of: Int(label)) {
            case .walkable: .floor
            case .background: .background
            case .object(let o):
                switch o {
                case .stairs: .levelChange
                case .door: .doorway
                case .person: .person
                default: .obstacle
                }
            }
            roleCache[label] = c
            return c
        }
        var cells = [GroundClass](repeating: .background, count: cols * rows)
        let sx = Double(map.width) / Double(cols), sy = Double(map.height) / Double(rows)
        for r in 0..<rows {
            for c in 0..<cols {
                var votes: [GroundClass: Int] = [:]
                for fy in [0.25, 0.5, 0.75] {
                    for fx in [0.25, 0.5, 0.75] {
                        let x = min(map.width - 1, Int((Double(c) + fx) * sx))
                        let y = min(map.height - 1, Int((Double(r) + fy) * sy))
                        votes[cls(map.at(x, y)), default: 0] += 1
                    }
                }
                // Ties prefer the more conservative class (anything over floor).
                cells[r * cols + c] = votes.max { a, b in
                    a.value != b.value ? a.value < b.value : (a.key == .floor && b.key != .floor)
                }!.key
            }
        }
        self.init(cols: cols, rows: rows, cells: cells)
    }

    @inline(__always) public func at(_ c: Int, _ r: Int) -> GroundClass { cells[r * cols + c] }
    @inline(__always) public func isConnectedFloor(_ c: Int, _ r: Int) -> Bool { connectedFloor[r * cols + c] }

    /// Upright-normalised centre of a cell.
    public func center(_ c: Int, _ r: Int) -> UprightPoint {
        UprightPoint((Double(c) + 0.5) / Double(cols), (Double(r) + 0.5) / Double(rows))
    }

    /// Share of the bottom band that is connected floor (how much ground evidence there is at all).
    public var bottomFloorShare: Double {
        let band = max(1, rows / 12)
        var n = 0, f = 0
        for r in (rows - band)..<rows { for c in 0..<cols { n += 1; if connectedFloor[r * cols + c] { f += 1 } } }
        return n > 0 ? Double(f) / Double(n) : 0
    }

    /// Flood fill (4-connected) over floor cells from the floor cells of the bottom band.
    static func bottomConnectedFloor(cols: Int, rows: Int, cells: [GroundClass]) -> [Bool] {
        var seen = [Bool](repeating: false, count: cols * rows)
        var stack: [Int] = []
        let band = max(1, rows / 12)
        for r in (rows - band)..<rows {
            for c in 0..<cols where cells[r * cols + c] == .floor {
                let i = r * cols + c
                if !seen[i] { seen[i] = true; stack.append(i) }
            }
        }
        while let i = stack.popLast() {
            let c = i % cols, r = i / cols
            for (dc, dr) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let nc = c + dc, nr = r + dr
                guard nc >= 0, nr >= 0, nc < cols, nr < rows else { continue }
                let j = nr * cols + nc
                if !seen[j], cells[j] == .floor { seen[j] = true; stack.append(j) }
            }
        }
        return seen
    }

    /// Where the near floor ends, per column, scanning upwards: the first non-floor cell above a connected floor cell
    /// (that is where a wall, object, stair or doorway meets the ground). Used to place obstacle footprints on the
    /// floor without trusting any instance separation.
    public func floorBoundaries() -> [(col: Int, row: Int, blocker: GroundClass)] {
        var out: [(Int, Int, GroundClass)] = []
        for c in 0..<cols {
            var r = rows - 1
            while r > 0 {
                if connectedFloor[r * cols + c] {
                    let above = cells[(r - 1) * cols + c]
                    if above != .floor { out.append((c, r, above)) }
                }
                r -= 1
            }
        }
        return out
    }
}
