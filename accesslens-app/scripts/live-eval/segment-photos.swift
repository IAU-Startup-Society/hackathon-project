// Live 2.0 evaluation harness (macOS): runs the DETR semantic segmentation Core ML model on photos, prints the model
// description, per-class pixel fractions and latency (3 runs; the first includes load/compile), and writes an overlay
// (objects red, walkable floor green) per photo. Local only: nothing leaves the Mac. See docs/live-2/05.
//
//   xcrun coremlcompiler compile ../../AccessLens/LiveModels/DETRResnet50SemanticSegmentationF16P8.mlpackage /tmp/m
//   swiftc -O segment-photos.swift -o /tmp/segment-photos
//   CU=ane /tmp/segment-photos /tmp/m/DETRResnet50SemanticSegmentationF16P8.mlmodelc <outdir> photo.jpg …   (CU: all|cpu|gpu|ane)
import AppKit
import CoreImage
import CoreML
import Foundation
import Vision

let args = CommandLine.arguments
let modelURL = URL(fileURLWithPath: args[1])
let outDir = URL(fileURLWithPath: args[2])
let config = MLModelConfiguration()
config.computeUnits = ProcessInfo.processInfo.environment["CU"] == "cpu" ? .cpuOnly : (ProcessInfo.processInfo.environment["CU"] == "gpu" ? .cpuAndGPU : (ProcessInfo.processInfo.environment["CU"] == "ane" ? .cpuAndNeuralEngine : .all))
let model = try MLModel(contentsOf: modelURL, configuration: config)
let d = model.modelDescription
print("inputs:", d.inputDescriptionsByName.map { "\($0.key): \($0.value)" })
print("outputs:", d.outputDescriptionsByName.map { "\($0.key): \($0.value)" })
let meta = d.metadata[.creatorDefinedKey] as? [String: String] ?? [:]
print("metadata keys:", Array(meta.keys), "author:", d.metadata[.author] ?? "-", "license:", d.metadata[.license] ?? "-")
var labels: [String] = []
for (k, v) in meta where v.count > 200 { print("meta", k, String(v.prefix(4000))) }
if let json = meta.values.first(where: { $0.contains("labels") || $0.hasPrefix("[") || $0.hasPrefix("{") }),
   let data = json.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) {
    if let arr = obj as? [String] { labels = arr }
    if let dict = obj as? [String: Any], let arr = dict["labels"] as? [String] { labels = arr }
}
let vnModel = try VNCoreMLModel(for: model)
let ctx = CIContext()
for path in args.dropFirst(3) {
    let url = URL(fileURLWithPath: path)
    guard let src = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { continue }
    let cg = ctx.createCGImage(src, from: src.extent)!
    let req = VNCoreMLRequest(model: vnModel)
    req.imageCropAndScaleOption = .scaleFill
    var times: [Int] = []
    for _ in 0..<3 {
        let t0 = CFAbsoluteTimeGetCurrent()
        try VNImageRequestHandler(cgImage: cg).perform([req])
        times.append(Int((CFAbsoluteTimeGetCurrent() - t0) * 1000))
    }
    guard let r = req.results?.first else { print("no results"); continue }
    var arr: MLMultiArray?
    if let fv = r as? VNCoreMLFeatureValueObservation { arr = fv.featureValue.multiArrayValue }
    if let pb = r as? VNPixelBufferObservation { print("pixel buffer out", CVPixelBufferGetWidth(pb.pixelBuffer), CVPixelBufferGetPixelFormatType(pb.pixelBuffer)) }
    guard let a = arr else { print(type(of: r)); continue }
    let shape = a.shape.map(\.intValue)
    let h = shape[shape.count - 2], w = shape[shape.count - 1]
    var counts: [Int: Int] = [:]
    var cls = [Int](repeating: 0, count: w * h)
    for i in 0..<(w * h) { let c = a[i].intValue; cls[i] = c; counts[c, default: 0] += 1 }
    print(url.lastPathComponent, "shape", shape, "type", a.dataType.rawValue, "ms", times)
    for (c, n) in counts.sorted(by: { $0.value > $1.value }).prefix(10) {
        let name = c < labels.count ? labels[c] : "?"
        print(String(format: "   %3d %-24@ %.3f", c, name as NSString, Double(n) / Double(w * h)))
    }
    // Overlay: chairs/furniture-ish red, floor green.
    var rgba = [UInt8](repeating: 0, count: w * h * 4)
    for i in 0..<(w * h) {
        let name = cls[i] < labels.count ? labels[cls[i]] : ""
        if name.hasPrefix("floor") || name.hasPrefix("rug") || name.hasPrefix("pavement") || name == "road" {
            rgba[i*4+1] = 200; rgba[i*4+3] = 110
        } else if ["chair", "couch", "dining table", "bench", "suitcase", "backpack", "handbag", "potted plant", "bed", "toilet", "bottle", "cup", "tv", "laptop", "box", "stairs", "door-stuff", "table-merged"].contains(name) {
            rgba[i*4] = 255; rgba[i*4+3] = 150
        }
    }
    let cs = CGColorSpaceCreateDeviceRGB()
    let maskCG = CGContext(data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    let over = CIImage(cgImage: maskCG).transformed(by: CGAffineTransform(scaleX: src.extent.width / CGFloat(w), y: src.extent.height / CGFloat(h)))
    let out = over.composited(over: CIImage(cgImage: cg))
    let rep = NSBitmapImageRep(cgImage: ctx.createCGImage(out, from: src.extent)!)
    try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.6])!
        .write(to: outDir.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-detr.jpg"))
}
