// Live 2.0 evaluation harness (macOS): Apple Vision VNGenerateForegroundInstanceMaskRequest on photos — per-instance
// stats, latency and a red overlay per photo. Kept to reproduce why it was NOT chosen (docs/live-2/01 §2.1).
//   swiftc -O foreground-mask-photos.swift -o /tmp/fgmask && /tmp/fgmask <outdir> photo.jpg …
import AppKit
import CoreImage
import Foundation
import Vision

let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args[1])
let ctx = CIContext()
for path in args.dropFirst(2) {
    let url = URL(fileURLWithPath: path)
    guard let src = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { print("skip", path); continue }
    let cg = ctx.createCGImage(src, from: src.extent)!
    let handler = VNImageRequestHandler(cgImage: cg)
    let req = VNGenerateForegroundInstanceMaskRequest()
    var times: [Double] = []
    var obs: VNInstanceMaskObservation?
    for _ in 0..<4 {
        let t0 = CFAbsoluteTimeGetCurrent()
        try handler.perform([req])
        times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        obs = req.results?.first
    }
    guard let o = obs else { print(url.lastPathComponent, "no result", times); continue }
    let mask = o.instanceMask
    CVPixelBufferLockBaseAddress(mask, .readOnly)
    let w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask), bpr = CVPixelBufferGetBytesPerRow(mask)
    let base = CVPixelBufferGetBaseAddress(mask)!.assumingMemoryBound(to: UInt8.self)
    var stats: [Int: (n: Int, x0: Int, y0: Int, x1: Int, y1: Int)] = [:]
    for y in 0..<h { for x in 0..<w { let v = Int(base[y * bpr + x]); if v == 0 { continue }
        var s = stats[v] ?? (0, x, y, x, y); s.n += 1; s.x0 = min(s.x0, x); s.y0 = min(s.y0, y); s.x1 = max(s.x1, x); s.y1 = max(s.y1, y); stats[v] = s } }
    CVPixelBufferUnlockBaseAddress(mask, .readOnly)
    print(url.lastPathComponent, "img \(cg.width)x\(cg.height) mask \(w)x\(h) instances \(o.allInstances.count) ms", times.map { Int($0) })
    for (k, s) in stats.sorted(by: { $0.key < $1.key }) {
        print(String(format: "  #%d area %.3f box [%.2f %.2f %.2f %.2f]", k, Double(s.n) / Double(w * h),
                     Double(s.x0) / Double(w), Double(s.y0) / Double(h), Double(s.x1 + 1) / Double(w), Double(s.y1 + 1) / Double(h)))
    }
    // Overlay: each instance in a different tint.
    let scaled = try o.generateScaledMaskForImage(forInstances: o.allInstances, from: handler)
    let m = CIImage(cvPixelBuffer: scaled)
    let red = CIImage(color: CIColor(red: 1, green: 0, blue: 0, alpha: 0.55)).cropped(to: src.extent)
    let tinted = red.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: m])
    let out = tinted.composited(over: CIImage(cgImage: cg))
    let rep = NSBitmapImageRep(cgImage: ctx.createCGImage(out, from: src.extent)!)
    try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.7])!
        .write(to: outDir.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-mask.jpg"))
}
