import Foundation
import simd

/// A per-pixel class map from a semantic segmentation model, covering the **upright** frame with no letterbox
/// (scale-fill): cell `(c, r)` is upright-normalised `((c + 0.5)/width, (r + 0.5)/height)`.
public struct SegmentationMap: Sendable, Equatable {
    public let width: Int
    public let height: Int
    /// Row-major class indices, `width × height`.
    public let classes: [UInt16]

    public init(width: Int, height: Int, classes: [UInt16]) {
        precondition(classes.count == width * height, "class map size mismatch")
        self.width = width
        self.height = height
        self.classes = classes
    }

    @inline(__always) public func at(_ x: Int, _ y: Int) -> UInt16 { classes[y * width + x] }
}

/// A binary mask cropped to its bounding box in map pixels.
public struct InstanceMask: Sendable, Equatable {
    /// Bounding box in map pixels: `[minX, maxX] × [minY, maxY]` inclusive.
    public let minX: Int, minY: Int, maxX: Int, maxY: Int
    /// Row-major bits of the box, `boxWidth × boxHeight`, 1 = object.
    public let bits: [UInt8]
    /// Size of the full map this mask belongs to.
    public let mapWidth: Int, mapHeight: Int

    public init(minX: Int, minY: Int, maxX: Int, maxY: Int, bits: [UInt8], mapWidth: Int, mapHeight: Int) {
        self.minX = minX; self.minY = minY; self.maxX = maxX; self.maxY = maxY
        self.bits = bits
        self.mapWidth = mapWidth; self.mapHeight = mapHeight
    }

    public var boxWidth: Int { maxX - minX + 1 }
    public var boxHeight: Int { maxY - minY + 1 }
    public var pixelCount: Int { bits.reduce(0) { $0 + Int($1) } }

    @inline(__always) public func contains(_ x: Int, _ y: Int) -> Bool {
        guard x >= minX, x <= maxX, y >= minY, y <= maxY else { return false }
        return bits[(y - minY) * boxWidth + (x - minX)] != 0
    }

    /// Bounding box in upright-normalised space (pixel edges).
    public var rect: UprightRect {
        let w = Double(mapWidth), h = Double(mapHeight)
        let x0: Double = Double(minX) / w, y0: Double = Double(minY) / h
        let x1: Double = Double(maxX + 1) / w, y1: Double = Double(maxY + 1) / h
        return UprightRect(x0: x0, y0: y0, x1: x1, y1: y1)
    }

    /// Intersection-over-union with another mask of the same map size (pixel-exact).
    public func iou(_ o: InstanceMask) -> Double {
        let x0 = max(minX, o.minX), x1 = min(maxX, o.maxX), y0 = max(minY, o.minY), y1 = min(maxY, o.maxY)
        var inter = 0
        if x0 <= x1, y0 <= y1 {
            for y in y0...y1 { for x in x0...x1 where contains(x, y) && o.contains(x, y) { inter += 1 } }
        }
        let union = pixelCount + o.pixelCount - inter
        return union > 0 ? Double(inter) / Double(union) : 0
    }
}

/// Where an object meets the ground in the image (map pixels → upright-normalised). Used for raycasts and the
/// image-only path heuristic. Only meaningful when `floorContact` is high.
public struct GroundFootprint: Sendable, Equatable {
    public let left: UprightPoint
    public let right: UprightPoint
    public let center: UprightPoint
}

/// One connected region of one object label in one frame.
public struct SegmentedInstance: Sendable, Equatable {
    public let objectClass: LiveObjectClass
    /// Model label (e.g. `chair`), for diagnostics and the cloud hint.
    public let label: String
    public let classIndex: Int
    public let mask: InstanceMask
    /// Fraction of the region's bottom edge that sits directly on walkable pixels (0…1): evidence it stands on the floor.
    public let floorContact: Double
    public let footprint: GroundFootprint
    /// Region touches the image border (partially out of frame).
    public let touchesBorder: Bool
    /// Separate runs of columns where the region meets the floor (path-first audit, docs/path-first/01 §3): a
    /// semantic model returns touching chairs as one region, so two or more runs mean "possibly several objects".
    /// Never used to invent separate outlines.
    public var contactRuns: Int = 0

    /// Possibly more than one chair merged into one region (semantic segmentation has no instances): separate bases
    /// on the floor *and* a region much wider than tall. A hedge for the details text only — never a count.
    public var mayBeGroup: Bool {
        objectClass == .chair && contactRuns >= 2 && rect.width >= 1.6 * rect.height
    }

    public var rect: UprightRect { mask.rect }
    /// Area as a fraction of the image.
    public var areaFraction: Double { Double(mask.pixelCount) / Double(mask.mapWidth * mask.mapHeight) }
}

/// Turns a class map into instances: 4-connected components per object label, filtered by size and (for unknown
/// labels) by floor contact. Pure and deterministic.
public struct InstanceExtractor: Sendable {
    public var labelMap: SegmentationLabelMap
    /// Smallest region kept, as a fraction of the image.
    public var minAreaFraction: Double = 0.0015
    /// Unknown-label regions need this much floor contact and must not be huge (likely mislabelled background).
    public var unknownMinFloorContact: Double = 0.35
    public var unknownMaxExtent: Double = 0.6
    /// Pixels searched below a region's bottom edge for walkable ground.
    public var contactSearchDepth = 3
    /// Same-label fragments closer than this (fraction of the image) are merged into one object — only when they
    /// are stacked vertically (an object cut by a horizontal occluder such as a table edge). Side-by-side fragments
    /// are usually separate objects (two chairs) and are no longer merged (path-first audit, IMG_7165).
    public var mergeGap = 0.02
    /// Minimum horizontal overlap (share of the narrower fragment's width) for a merge.
    public var mergeMinHorizontalOverlap = 0.5

    public init(labelMap: SegmentationLabelMap) {
        self.labelMap = labelMap
    }

    public func extract(_ map: SegmentationMap) -> [SegmentedInstance] {
        let w = map.width, h = map.height, n = w * h
        // Object class per label index (nil = not an object).
        var objectOf = [LiveObjectClass?](repeating: nil, count: Int(map.classes.max() ?? 0) + 1)
        var walkable = [Bool](repeating: false, count: objectOf.count)
        for i in objectOf.indices {
            switch labelMap.role(of: i) {
            case .object(let c): objectOf[i] = c
            case .walkable: walkable[i] = true
            case .background: break
            }
        }
        var visited = [Bool](repeating: false, count: n)
        var out: [SegmentedInstance] = []
        let minPixels = max(4, Int(minAreaFraction * Double(n)))
        var stack: [Int] = []
        stack.reserveCapacity(4096)

        // 1. Connected components per object label (fragments down to a quarter of the minimum size are kept so they
        //    can be merged).
        struct Comp { var label: Int; var pixels: [Int]; var minX: Int; var minY: Int; var maxX: Int; var maxY: Int }
        var comps: [Comp] = []
        for start in 0..<n where !visited[start] {
            let label = Int(map.classes[start])
            guard objectOf[label] != nil else { visited[start] = true; continue }
            var c = Comp(label: label, pixels: [], minX: w, minY: h, maxX: 0, maxY: 0)
            stack.append(start)
            visited[start] = true
            while let p = stack.popLast() {
                c.pixels.append(p)
                let x = p % w, y = p / w
                c.minX = min(c.minX, x); c.maxX = max(c.maxX, x); c.minY = min(c.minY, y); c.maxY = max(c.maxY, y)
                if x > 0 { visit(p - 1) }
                if x < w - 1 { visit(p + 1) }
                if y > 0 { visit(p - w) }
                if y < h - 1 { visit(p + w) }
            }
            func visit(_ q: Int) {
                if !visited[q], Int(map.classes[q]) == label { visited[q] = true; stack.append(q) }
            }
            if c.pixels.count >= max(2, minPixels / 4) { comps.append(c) }
        }

        // 2. Merge fragments of the same label whose boxes are within `mergeGap` of each other (an object cut by a
        //    thin occluder such as a door frame, chair back slats, a table leg). Touching objects of one class were
        //    already one region; this adds near-touching ones too (documented limit).
        let gx = Int((mergeGap * Double(w)).rounded()), gy = Int((mergeGap * Double(h)).rounded())
        var merged = true
        while merged && gx + gy > 0 {
            merged = false
            outer: for i in comps.indices {
                for j in comps.indices where j > i && comps[j].label == comps[i].label {
                    let a = comps[i], b = comps[j]
                    let overlapX = min(a.maxX, b.maxX) - max(a.minX, b.minX) + 1
                    let narrower = min(a.maxX - a.minX + 1, b.maxX - b.minX + 1)
                    let overlapY = min(a.maxY, b.maxY) - max(a.minY, b.minY) + 1
                    let shorter = min(a.maxY - a.minY + 1, b.maxY - b.minY + 1)
                    // Stacked (cut by a horizontal occluder), or side by side across a hair-thin vertical occluder
                    // with the same vertical extent and the same floor line (one object behind a door frame).
                    let stacked = Double(overlapX) >= mergeMinHorizontalOverlap * Double(narrower)
                    let sameObjectBehindFrame = overlapX >= -max(1, gx / 2) && Double(overlapY) >= 0.8 * Double(shorter)
                        && abs(a.maxY - b.maxY) <= max(1, gy / 2)
                    if a.minX - gx <= b.maxX, b.minX - gx <= a.maxX, a.minY - gy <= b.maxY, b.minY - gy <= a.maxY,
                       mergeMinHorizontalOverlap <= 0 || stacked || sameObjectBehindFrame {
                        comps[i].pixels += b.pixels
                        comps[i].minX = min(a.minX, b.minX); comps[i].maxX = max(a.maxX, b.maxX)
                        comps[i].minY = min(a.minY, b.minY); comps[i].maxY = max(a.maxY, b.maxY)
                        comps.remove(at: j)
                        merged = true
                        break outer
                    }
                }
            }
        }

        // 3. Features per (merged) component.
        for c in comps {
            let label = c.label
            guard let cls = objectOf[label], c.pixels.count >= minPixels else { continue }
            let component = c.pixels
            let minX = c.minX, minY = c.minY, maxX = c.maxX, maxY = c.maxY
            let bw = maxX - minX + 1, bh = maxY - minY + 1
            var bits = [UInt8](repeating: 0, count: bw * bh)
            for p in component { bits[(p / w - minY) * bw + (p % w - minX)] = 1 }
            let mask = InstanceMask(minX: minX, minY: minY, maxX: maxX, maxY: maxY, bits: bits, mapWidth: w, mapHeight: h)

            // Bottom edge per column: lowest object pixel; contact if walkable within `contactSearchDepth` below.
            var bottoms = [Int](repeating: -1, count: bw)
            for p in component {
                let x = p % w - minX, y = p / w
                if y > bottoms[x] { bottoms[x] = y }
            }
            var edgeColumns = 0, contactColumns = 0
            var runs = 0, inRun = false, gap = 0
            let footLineForRuns = maxY - max(1, bh / 4)
            for (i, by) in bottoms.enumerated() {
                var contact = false
                if by >= 0 {
                    edgeColumns += 1
                    let x = minX + i
                    var y = by + 1
                    while y < min(h, by + 1 + contactSearchDepth) {
                        if walkable[Int(map.at(x, y))] { contactColumns += 1; contact = true; break }
                        y += 1
                    }
                }
                // Count runs of columns that meet the floor at the foot line, separated by ≥ ~2 % of the image width.
                if contact && by >= footLineForRuns {
                    if !inRun && (runs == 0 || gap >= max(2, w / 50)) { runs += 1 }
                    inRun = true
                    gap = 0
                } else {
                    inRun = false
                    gap += 1
                }
            }
            let floorContact = edgeColumns > 0 ? Double(contactColumns) / Double(edgeColumns) : 0
            let touchesBorder = minX == 0 || minY == 0 || maxX == w - 1 || maxY == h - 1

            if cls == .unknownObject {
                let extentOK = Double(bw) / Double(w) <= unknownMaxExtent && Double(bh) / Double(h) <= unknownMaxExtent
                guard floorContact >= unknownMinFloorContact, extentOK else { continue }
            }

            // Footprint: columns whose bottom is in the lowest quarter of the region (legs/base), leftmost/rightmost.
            let footLine = maxY - max(1, bh / 4)
            var fl = -1, fr = -1
            for (i, by) in bottoms.enumerated() where by >= footLine {
                if fl < 0 { fl = i }
                fr = i
            }
            if fl < 0 { fl = 0; fr = bw - 1 }
            let toNorm = { (x: Int, y: Int) in UprightPoint((Double(x) + 0.5) / Double(w), (Double(y) + 1.0) / Double(h)) }
            let left = toNorm(minX + fl, bottoms[fl] < 0 ? maxY : bottoms[fl])
            let right = toNorm(minX + fr, bottoms[fr] < 0 ? maxY : bottoms[fr])
            let center = UprightPoint((left.x + right.x) / 2, Double(maxY + 1) / Double(h))

            var instance = SegmentedInstance(
                objectClass: cls, label: labelMap.label(of: label), classIndex: label, mask: mask,
                floorContact: floorContact, footprint: GroundFootprint(left: left, right: right, center: center),
                touchesBorder: touchesBorder
            )
            instance.contactRuns = runs
            out.append(instance)
        }
        return out.sorted { $0.mask.pixelCount > $1.mask.pixelCount }
    }
}

/// Pixel-boundary contours of an instance mask, in map-pixel coordinates (corners at integers), as closed loops.
/// Outer boundaries and holes (e.g. the gap between chair legs) both come out as loops. Simplified with
/// Douglas–Peucker so a loop has tens of points, not hundreds.
public enum MaskContour {
    public static func loops(of mask: InstanceMask, tolerance: Double = 0.8, minLoopLength: Int = 6) -> [[SIMD2<Double>]] {
        let bw = mask.boxWidth, bh = mask.boxHeight
        @inline(__always) func v(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && y >= 0 && x < bw && y < bh && mask.bits[y * bw + x] != 0
        }
        // Edges between grid points (corner coordinates), oriented so the object is on the left.
        struct P: Hashable { let x: Int, y: Int }
        var next: [P: [P]] = [:]
        func edge(_ a: P, _ b: P) { next[a, default: []].append(b) }
        // Trace on pixel boundaries: one unit edge between each set pixel and each unset 4-neighbour.
        for y in 0..<bh {
            for x in 0..<bw where v(x, y) {
                if !v(x, y - 1) { edge(P(x: x, y: y), P(x: x + 1, y: y)) }          // top, left→right
                if !v(x + 1, y) { edge(P(x: x + 1, y: y), P(x: x + 1, y: y + 1)) }  // right, top→bottom
                if !v(x, y + 1) { edge(P(x: x + 1, y: y + 1), P(x: x, y: y + 1)) }  // bottom, right→left
                if !v(x - 1, y) { edge(P(x: x, y: y + 1), P(x: x, y: y)) }          // left, bottom→top
            }
        }
        var loops: [[SIMD2<Double>]] = []
        while let start = next.keys.first {
            var loop: [P] = [start]
            var cur = start
            while true {
                guard var outs = next[cur], let to = outs.popLast() else { break }
                next[cur] = outs.isEmpty ? nil : outs
                if to == start { break }
                loop.append(to)
                cur = to
                if loop.count > 4 * (bw + 1) * (bh + 1) { break } // safety
            }
            if next[start]?.isEmpty == true { next[start] = nil }
            guard loop.count >= minLoopLength else { continue }
            let pts = loop.map { SIMD2(Double($0.x + mask.minX), Double($0.y + mask.minY)) }
            loops.append(simplifyClosed(pts, tolerance: tolerance))
        }
        return loops.sorted { $0.count > $1.count }
    }

    /// Douglas–Peucker on a closed loop (split at the two farthest-apart points).
    static func simplifyClosed(_ pts: [SIMD2<Double>], tolerance: Double) -> [SIMD2<Double>] {
        guard pts.count > 4 else { return pts }
        var far = 0, best = 0.0
        for (i, p) in pts.enumerated() {
            let d = simd_length_squared(p - pts[0])
            if d > best { best = d; far = i }
        }
        let a = Array(pts[0...far]), b = Array(pts[far...]) + [pts[0]]
        let sa = simplify(a, tolerance), sb = simplify(b, tolerance)
        return Array(sa.dropLast()) + Array(sb.dropLast())
    }

    static func simplify(_ pts: [SIMD2<Double>], _ tol: Double) -> [SIMD2<Double>] {
        guard pts.count > 2 else { return pts }
        let a = pts.first!, b = pts.last!
        let ab = b - a, len = simd_length(ab)
        var idx = 0, maxD = 0.0
        for i in 1..<(pts.count - 1) {
            let ap = pts[i] - a
            let d = len > 0 ? abs(ab.x * ap.y - ab.y * ap.x) / len : simd_length(ap)
            if d > maxD { maxD = d; idx = i }
        }
        if maxD <= tol { return [a, b] }
        let left = simplify(Array(pts[0...idx]), tol), right = simplify(Array(pts[idx...]), tol)
        return Array(left.dropLast()) + right
    }
}
