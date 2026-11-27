// Live 2.0 evaluation (macOS) of the SHIPPING on-device path: CoreMLSemanticSegmenter → InstanceExtractor →
// TraversabilityEngine (image-only, as on a single frame before AR geometry), against docs/live-2/eval/annotations.json.
// Built and run by scripts/live-eval/run-eval.sh. Reports detection recall (strict and lenient), box overlap of
// matched objects, false positives (all / shown as a warning), path-relation agreement, and model latency.
// Box-level only: there are no reference pixel masks, so no mask IoU is claimed.
import CoreImage
import CoreML
import Domain
import Foundation
import SpatialKit

struct Annotations: Decodable {
    struct Obj: Decodable { let `class`: String; let box: [Double]; let optional: Bool?; let ignore: Bool?; let unsupported: Bool?; let path: String? }
    struct Frame: Decodable { let id: String; let file: String; let lighting: String; let objects: [Obj] }
    let frames: [Frame]
}

let args = CommandLine.arguments
let ann = try JSONDecoder().decode(Annotations.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let root = URL(fileURLWithPath: args[2])
let modelURL = URL(fileURLWithPath: args[3])
let units: MLComputeUnits = ProcessInfo.processInfo.environment["CU"] == "cpu" ? .cpuOnly : .all
let model = try CoreMLSemanticSegmenter(modelURL: modelURL, computeUnits: units)
var extractor = InstanceExtractor(labelMap: model.labelMap)
// Path-first audit: AL_MERGE_OVERLAP=0 reproduces the Live 2.0 merge rule (side-by-side fragments merged).
if let v = ProcessInfo.processInfo.environment["AL_MERGE_OVERLAP"], let d = Double(v) { extractor.mergeMinHorizontalOverlap = d }
let engine = TraversabilityEngine()
let ctx = CIContext()

func compatible(_ ref: String, _ c: LiveObjectClass) -> Bool {
    switch ref {
    case "chair": [.chair, .sofa, .bench].contains(c)
    case "table": c == .table
    case "stairs": c == .stairs
    case "door": c == .door
    case "unknown_object": c != .person && !c.isStructural
    default: false
    }
}

var refs = 0, strict = 0, lenient = 0, fpAll = 0, fpShown = 0, predTotal = 0
var ious: [Double] = [], times: [Double] = []
var pathTotal = 0, pathAgree = 0
var perFrame: [[String: Any]] = []
var unsupported: [String: Int] = [:]

for f in ann.frames {
    let url = root.appendingPathComponent(f.file)
    guard let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
          let cg = ctx.createCGImage(ci, from: ci.extent) else { print("skip", f.id); continue }
    _ = try model.segment(cgImage: cg) // warm-up
    let t0 = CFAbsoluteTimeGetCurrent()
    let map = try model.segment(cgImage: cg)
    times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
    let inst = extractor.extract(map)
    let assessed = inst.map { i in
        (i, engine.assess(TraversabilityInput(objectClass: i.objectClass, ground: nil, footprint: i.footprint, floorContact: i.floorContact,
                                              semantic: nil, confirmed: true, trackingNormal: true), needs: .unspecified))
    }
    predTotal += inst.count
    var detected: [String] = []
    for o in f.objects {
        if o.unsupported == true { unsupported[o.class, default: 0] += 1; continue }
        if o.optional == true || o.ignore == true { continue }
        refs += 1
        let r = UprightRect(o.box)!
        let cands = assessed.filter { compatible(o.class, $0.0.objectClass) }
        let best = cands.map { ($0, $0.0.rect.iou(r)) }.max { $0.1 < $1.1 }
        let covered = cands.contains { r.coverage(by: $0.0.rect) >= 0.5 && $0.0.rect.coverage(by: r) >= 0.2 }
        if let b = best, b.1 >= 0.3 { strict += 1; ious.append(b.1) }
        if (best?.1 ?? 0) >= 0.3 || covered {
            lenient += 1
            detected.append(o.class)
            if let p = o.path, let m = (best.map { $0.0 } ?? cands.first { r.coverage(by: $0.0.rect) >= 0.5 }) {
                pathTotal += 1
                let a = m.1
                let predicted = a.has(.inEstimatedPath) ? "in" : a.has(.atPathEdge) ? "edge" : "away"
                if predicted == p || (p == "away" && a.state == .outsideEstimatedPath) { pathAgree += 1 }
            }
        }
    }
    // False positives: predictions overlapping no annotated object (scored, optional or ignored).
    let allRefs = f.objects.filter { $0.unsupported != true }.compactMap { UprightRect($0.box) }
    for (i, a) in assessed where !allRefs.contains(where: { i.rect.coverage(by: $0) >= 0.2 || $0.coverage(by: i.rect) >= 0.3 }) {
        fpAll += 1
        if a.state != .outsideEstimatedPath { fpShown += 1 }
        print("  FP \(f.id): \(i.label) \(a.state.rawValue) box \(i.rect.array.map { String(format: "%.2f", $0) })")
    }
    perFrame.append(["id": f.id, "lighting": f.lighting, "predicted": assessed.map { "\($0.0.label)→\($0.1.state.rawValue)" }, "detected": detected])
    print(f.id, "pred:", assessed.map { "\($0.0.label)(\($0.1.state.rawValue))" }.joined(separator: ", "))
}

let report: [String: Any] = [
    "date": ISO8601DateFormatter().string(from: Date()), "computeUnits": units == .all ? "all" : "cpuOnly",
    "frames": ann.frames.count, "scoredObjects": refs,
    "recallStrict_IoU0.3": refs > 0 ? Double(strict) / Double(refs) : 0, "recallLenient": refs > 0 ? Double(lenient) / Double(refs) : 0,
    "meanBoxIoUMatched": ious.isEmpty ? 0 : ious.reduce(0, +) / Double(ious.count),
    "predictions": predTotal, "falsePositivesAll": fpAll, "falsePositivesShownAsWarning": fpShown,
    "pathRelationAgreement": pathTotal > 0 ? Double(pathAgree) / Double(pathTotal) : 0, "pathRelationsCompared": pathTotal,
    "modelMsMedian": times.sorted()[times.count / 2], "unsupportedReferenceObjects": unsupported, "perFrame": perFrame,
]
print(String(data: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)!)
