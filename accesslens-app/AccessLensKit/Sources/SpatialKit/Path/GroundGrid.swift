import Foundation
import simd

/// Evidence state of one ground cell. Missing evidence is `unknown` — never free, never blocked.
public enum GroundCellState: UInt8, Sendable, Hashable {
    case unknown = 0
    /// Floor was seen here (connected to where the person is). Not a statement that anyone can pass.
    case observedFloor
    /// Something stands on the floor here (object, wall, person).
    case occupied
    /// Start of stairs.
    case levelChange
    /// Bottom of a doorway (width and state unknown).
    case doorway
}

/// How the floor height used for projection was obtained.
public enum FloorSupport: String, Sendable, Hashable {
    /// An ARKit plane anchor classified as floor.
    case classifiedFloorPlane
    /// A detected horizontal ARKit plane well below the camera.
    case horizontalPlane
    /// ARKit's estimated plane (raycast) — metric but rough.
    case estimatedPlane
}

/// A floor plane at world height `y` with how it was found.
public struct FloorPlane: Sendable, Equatable {
    public var y: Float
    public var support: FloorSupport
    public init(y: Float, support: FloorSupport) {
        self.y = y
        self.support = support
    }
}

/// One projected observation on the floor plane (world x/z, metres).
public struct GroundObservation: Sendable, Equatable {
    public var x: Float
    public var z: Float
    public var state: GroundCellState
}

/// Projects image cells of one analysed frame onto a horizontal floor plane (docs/path-first/04 §4). Pure.
///
/// Only the near floor (connected to the bottom of the image) and the points where something meets that floor are
/// projected. Rays that graze the plane (shallow angle) or land beyond `maxRange` are rejected: their position error
/// is too large. Pixels above the floor (object bodies, walls) are never projected — that would place them far
/// behind their real position.
public struct GroundProjector: Sendable {
    public var minGrazingSin: Float = 0.12 // ≈ 7° below the horizon
    public var maxRange: Float = 6.0
    /// Analyse every n-th cell of the class grid for floor (boundaries are always projected).
    public var floorStride = 2

    public init() {}

    public func observations(grid g: GroundClassGrid, frame: LiveFrameContext, floor: FloorPlane) -> [GroundObservation] {
        let geo = KeyframeGeometry(cameraTransform: frame.cameraTransform, intrinsics: frame.intrinsics, imageTransform: frame.imageTransform)
        var out: [GroundObservation] = []
        out.reserveCapacity(g.cols * g.rows / (floorStride * floorStride) + g.cols * 2)
        func project(_ p: UprightPoint) -> SIMD2<Float>? {
            let ray = geo.worldRay(normalizedUpright: p)
            guard ray.direction.y < -minGrazingSin else { return nil }
            let t = (floor.y - ray.origin.y) / ray.direction.y
            guard t > 0 else { return nil }
            let w = ray.point(at: t)
            let horizontal = simd_length(SIMD2(w.x - ray.origin.x, w.z - ray.origin.z))
            guard horizontal <= maxRange else { return nil }
            return SIMD2(w.x, w.z)
        }
        for r in stride(from: 0, to: g.rows, by: floorStride) {
            for c in stride(from: 0, to: g.cols, by: floorStride) where g.isConnectedFloor(c, r) {
                if let w = project(g.center(c, r)) { out.append(GroundObservation(x: w.x, z: w.y, state: .observedFloor)) }
            }
        }
        for b in g.floorBoundaries() {
            // The contact line is the top edge of the floor cell.
            let p = UprightPoint((Double(b.col) + 0.5) / Double(g.cols), Double(b.row) / Double(g.rows))
            guard let w = project(p) else { continue }
            let state: GroundCellState = switch b.blocker {
            case .levelChange: .levelChange
            case .doorway: .doorway
            case .obstacle, .person, .background: .occupied
            case .floor: .observedFloor
            }
            out.append(GroundObservation(x: w.x, z: w.y, state: state))
        }
        return out
    }
}

/// Session-local, bounded, world-aligned 2D ground grid (ARKit world x/z, metres). Each cell keeps its latest evidence
/// and when it was seen. Cells expire to `unknown` — an object that went out of view is not assumed gone, and floor
/// seen a while ago is not assumed still free.
public struct GroundGrid: Sendable {
    public struct Cell: Sendable, Equatable {
        public var state: GroundCellState
        public var lastSeen: TimeInterval
        /// Consecutive frames this cell was seen as floor while it was marked occupied (hysteresis).
        public var clearVotes: UInt8
    }

    public let cellSize: Float
    public var floorTTL: TimeInterval = 6
    public var blockedTTL: TimeInterval = 10
    /// Floor seen this many frames in a row clears an occupied cell (one noisy frame does not erase a chair).
    public var clearVotesRequired: UInt8 = 2
    public var maxRadius: Float = 8
    public private(set) var cells: [Int64: Cell] = [:]
    public private(set) var floorY: Float?
    public private(set) var support: FloorSupport?

    public init(cellSize: Float = 0.1) {
        self.cellSize = cellSize
    }

    @inline(__always) func key(_ ix: Int32, _ iz: Int32) -> Int64 { Int64(ix) << 32 | Int64(UInt32(bitPattern: iz)) }
    @inline(__always) func index(_ v: Float) -> Int32 { Int32((v / cellSize).rounded(.down)) }

    public func state(x: Float, z: Float, now: TimeInterval) -> GroundCellState {
        guard let c = cells[key(index(x), index(z))] else { return .unknown }
        let ttl = c.state == .observedFloor ? floorTTL : blockedTTL
        return now - c.lastSeen <= ttl ? c.state : .unknown
    }

    public var count: Int { cells.count }

    /// Adds one frame's observations. A floor-height change of more than 0.25 m (a different level, or a bad plane)
    /// clears the grid: evidence from another level is never mixed in.
    public mutating func integrate(_ obs: [GroundObservation], floor: FloorPlane, now: TimeInterval, camera: SIMD3<Float>) {
        if let y = floorY, abs(y - floor.y) > 0.25 { cells.removeAll() }
        floorY = floor.y
        support = floor.support
        // Within one frame, blocking evidence wins over floor for the same cell.
        var frame: [Int64: GroundCellState] = [:]
        for o in obs {
            let k = key(index(o.x), index(o.z))
            if let existing = frame[k], existing != .observedFloor, o.state == .observedFloor { continue }
            frame[k] = o.state
        }
        for (k, s) in frame {
            var c = cells[k] ?? Cell(state: .unknown, lastSeen: 0, clearVotes: 0)
            let expired = now - c.lastSeen > (c.state == .observedFloor ? floorTTL : blockedTTL)
            if s == .observedFloor, !expired, c.state == .occupied || c.state == .levelChange || c.state == .doorway {
                c.clearVotes += 1
                if c.clearVotes >= clearVotesRequired { c.state = .observedFloor; c.clearVotes = 0 }
            } else {
                c.state = s
                c.clearVotes = 0
            }
            c.lastSeen = now
            cells[k] = c
        }
        // Bound memory: drop expired cells and cells far from the camera.
        let r2 = maxRadius * maxRadius
        cells = cells.filter { k, c in
            let ttl = c.state == .observedFloor ? floorTTL : blockedTTL
            guard now - c.lastSeen <= ttl else { return false }
            let x = (Float(Int32(truncatingIfNeeded: k >> 32)) + 0.5) * cellSize - camera.x
            let z = (Float(Int32(truncatingIfNeeded: k & 0xFFFF_FFFF)) + 0.5) * cellSize - camera.z
            return x * x + z * z <= r2
        }
    }

    public mutating func reset() {
        cells.removeAll()
        floorY = nil
        support = nil
    }
}
