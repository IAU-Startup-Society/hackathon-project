// AccessLens 3.0 path-first replay harness (macOS, developer only — docs/path-first/01 §2, 08 §2).
// Runs the SHIPPING SpatialKit code on still frames: DETR → class map → instances (with contact runs) → ground class
// grid (connected floor) → image-space passage. Writes, per frame, a diagnostic PNG (original image + connected floor
// tint, floor-boundary classes, object outlines, passage outline) and one JSON summary line. Outputs stay local
// (frames may show people); only aggregate counts go into the docs.
// Usage (via replay.sh): replay <model.mlmodelc> <outdir> <image>...
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import SpatialKit
import UniformTypeIdentifiers

let args = CommandLine.arguments
let model = try CoreMLSemanticSegmenter(modelURL: URL(fileURLWithPath: args[1]), computeUnits: .all)
let out = URL(fileURLWithPath: args[2])
let extractor = InstanceExtractor(labelMap: model.labelMap)
let analyzer = ImagePassageAnalyzer()
let ctx = CIContext()
var summary: [[String: Any]] = []

for path in args.dropFirst(3) {
    let url = URL(fileURLWithPath: path)
    guard let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
          let cg = ctx.createCGImage(ci, from: ci.extent) else { continue }
    let t0 = CFAbsoluteTimeGetCurrent()
    let map = try model.segment(cgImage: cg)
    let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000
    let instances = extractor.extract(map)
    let grid = GroundClassGrid(map: map, labelMap: model.labelMap)
    let result = analyzer.analyze(grid)

    // Class shares (whole image) — how much of the frame each ground class takes.
    var counts: [GroundClass: Int] = [:]
    for c in grid.cells { counts[c, default: 0] += 1 }
    let share = { (c: GroundClass) in Double(counts[c] ?? 0) / Double(grid.cells.count) }
    var row: [String: Any] = [
        "file": url.lastPathComponent, "modelMs": Int(ms),
        "floorShare": share(.floor), "doorShare": share(.doorway), "stairsShare": share(.levelChange),
        "connectedFloorBottom": grid.bottomFloorShare,
        "instances": instances.map { ["label": $0.label, "area": $0.areaFraction, "contactRuns": $0.contactRuns, "floorContact": $0.floorContact] },
    ]
    switch result {
    case .insufficientFloor: row["passage"] = "insufficientFloor"
    case .passage(let p): row["passage"] = ["end": p.end.rawValue, "topY": p.topY, "extent": p.extent]
    }
    summary.append(row)

    // Diagnostic drawing.
    let w = cg.width, h = cg.height
    guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
    g.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.35)); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
    // upright-normalised (top-left origin) → CG (bottom-left origin)
    func pt(_ p: UprightPoint) -> CGPoint { CGPoint(x: p.x * Double(w), y: (1 - p.y) * Double(h)) }
    let cw = Double(w) / Double(grid.cols), chh = Double(h) / Double(grid.rows)
    for r in 0..<grid.rows {
        for c in 0..<grid.cols {
            let color: CGColor? = switch grid.at(c, r) {
            case .floor: grid.isConnectedFloor(c, r) ? CGColor(red: 0.3, green: 0.8, blue: 1, alpha: 0.25) : CGColor(red: 0.3, green: 0.3, blue: 1, alpha: 0.12)
            case .doorway: CGColor(red: 1, green: 0.6, blue: 0, alpha: 0.3)
            case .levelChange: CGColor(red: 0.7, green: 0.2, blue: 1, alpha: 0.35)
            case .obstacle: CGColor(red: 1, green: 0.2, blue: 0.2, alpha: 0.2)
            case .person: CGColor(red: 1, green: 1, blue: 1, alpha: 0.2)
            case .background: nil
            }
            guard let color else { continue }
            g.setFillColor(color)
            g.fill(CGRect(x: Double(c) * cw, y: Double(h) - Double(r + 1) * chh, width: cw, height: chh))
        }
    }
    for b in grid.floorBoundaries() where b.blocker != .background {
        g.setFillColor(CGColor(red: 1, green: 1, blue: 0, alpha: 0.9))
        g.fill(CGRect(x: Double(b.col) * cw, y: Double(h) - Double(b.row) * chh - 2, width: cw, height: 4))
    }
    g.setLineWidth(max(2, Double(w) / 300))
    for i in instances {
        g.setStrokeColor(i.mayBeGroup ? CGColor(red: 1, green: 0.5, blue: 1, alpha: 1) : CGColor(red: 1, green: 0.3, blue: 0.3, alpha: 1))
        for loop in MaskContour.loops(of: i.mask) {
            let pts = loop.map { pt(UprightPoint($0.x / Double(map.width), $0.y / Double(map.height))) }
            g.addLines(between: pts); g.closePath()
        }
        g.strokePath()
    }
    if case .passage(let p) = result {
        g.setStrokeColor(CGColor(red: 0.78, green: 0.95, blue: 0.41, alpha: 1))
        g.setLineWidth(max(3, Double(w) / 150))
        g.setLineDash(phase: 0, lengths: [Double(w) / 40, Double(w) / 60])
        g.addLines(between: p.outline.map(pt)); g.closePath(); g.strokePath()
        g.setLineDash(phase: 0, lengths: [])
    }
    if let img = g.makeImage(),
       let dest = CGImageDestinationCreateWithURL(out.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-pathfirst.png") as CFURL, UTType.png.identifier as CFString, 1, nil) {
        CGImageDestinationAddImage(dest, img, nil)
        CGImageDestinationFinalize(dest)
    }
}
let data = try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys])
try data.write(to: out.appendingPathComponent("summary.json"))
print("frames:", summary.count, "→", out.path)
