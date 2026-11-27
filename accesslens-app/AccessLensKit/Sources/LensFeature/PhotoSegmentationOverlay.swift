import DesignSystem
import SpatialKit
import SwiftUI
import UIKit

/// Photo mode (Simulator, Tier C, or by choice): runs the same on-device segmentation on the analysed photo and draws
/// object-shaped masks. There is no AR geometry and only one frame, so the assessment is image-only and never
/// "observed obstruction" (red needs measured floor contact over several frames).
struct PhotoSegmentationOverlay: View {
    let evidence: LensModel.Evidence
    let needs: MobilityNeeds

    @State private var result: PhotoSegmentationResult?
    @State private var failed = false

    var body: some View {
        GeometryReader { geo in
            if let result {
                Canvas { ctx, size in
                    if let mask = result.mask {
                        ctx.draw(Image(decorative: mask, scale: 1), in: CGRect(origin: .zero, size: size))
                    }
                    let sx = size.width / CGFloat(result.mapSize.width), sy = size.height / CGFloat(result.mapSize.height)
                    for item in result.items {
                        var path = Path()
                        for loop in item.contours where loop.count > 2 {
                            path.addLines(loop.map { CGPoint(x: $0.x * sx, y: $0.y * sy) })
                            path.closeSubpath()
                        }
                        let width: CGFloat = item.style == .neutral ? 1 : 2
                        ctx.stroke(path, with: .color(color(item.style)), style: StrokeStyle(lineWidth: width, dash: item.style == .obstruction ? [] : [7, 4]))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .overlay(alignment: .bottomLeading) {
                    Text(L("On-device: \(result.items.count) objects · image only, distance unknown · \(Int(result.ms)) ms"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, Spacing.xs)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.65), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(Spacing.xs)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("On-device detection on this photo:") + " " + result.items.map(\.spoken).joined(separator: "; ") + result.debug)
                .accessibilityIdentifier("lens.photo.segmentation")
            }
        }
        .task(id: evidence.clientFrameId) { await run() }
        .onChange(of: needs) { _, _ in Task { await run() } }
    }

    private func color(_ s: OverlayStyle) -> Color {
        switch s {
        case .obstruction: .red
        case .potential: .orange
        case .positive: .green
        case .unknown: .white
        case .neutral: .gray
        }
    }

    private func run() async {
        guard let engine = PhotoSegmentation.engine(),
              let cg = UIImage(data: evidence.jpeg)?.cgImage,
              let out = try? await engine.run(stillImage: cg) else { failed = true; return }
        let traversal = TraversabilityEngine()
        var items: [PhotoSegmentationResult.Item] = []
        for inst in out.instances {
            let a = traversal.assess(TraversabilityInput(
                objectClass: inst.objectClass, ground: nil, footprint: inst.footprint, floorContact: inst.floorContact,
                semantic: nil, confirmed: false, trackingNormal: true
            ), needs: needs)
            // A single photo shows every detected object; outside-the-path ones stay neutral (thin grey, no warning).
            let style = OverlayStyle(a.state)
            items.append(.init(
                instance: inst, style: style, contours: MaskContour.loops(of: inst.mask),
                spoken: LiveText.objectName(inst.objectClass) + ", " + LiveText.stateText(a)
            ))
        }
        let mask = PhotoSegmentation.maskImage(items: items, size: PixelSize(width: out.map.width, height: out.map.height))
        var debug = ""
        #if DEBUG
        if UserDefaults.standard.string(forKey: "ALLensDemoPhotos") != nil {
        var counts: [UInt16: Int] = [:]
        for c in out.map.classes { counts[c, default: 0] += 1 }
        debug = " [debug \(cg.width)x\(cg.height) " + counts.sorted { $0.value > $1.value }.prefix(6).map {
            "\(engine.adapter.labelMap.label(of: Int($0.key))) \(String(format: "%.3f", Double($0.value) / Double(out.map.classes.count)))"
        }.joined(separator: ", ") + "]"
        }
        #endif
        result = PhotoSegmentationResult(mapSize: PixelSize(width: out.map.width, height: out.map.height), items: items, mask: mask, ms: out.ms, debug: debug)
    }
}

struct PhotoSegmentationResult {
    struct Item {
        let instance: SegmentedInstance
        let style: OverlayStyle
        let contours: [[SIMD2<Double>]]
        let spoken: String
    }

    let mapSize: PixelSize
    let items: [Item]
    let mask: CGImage?
    let ms: Double
    var debug = ""
}

@MainActor
enum PhotoSegmentation {
    private static var cached: SegmentationEngine?
    private static var tried = false

    static func engine() -> SegmentationEngine? {
        if !tried {
            tried = true
            if case .success(let e) = LiveVisionPipeline.makeEngine() { cached = e }
        }
        return cached
    }

    static func maskImage(items: [PhotoSegmentationResult.Item], size: PixelSize) -> CGImage? {
        LiveOverlayUIView.maskImage(
            items: items.map { LiveRenderItem(id: 0, track: LiveTrack.still($0.instance), style: $0.style, contours: []) },
            size: size, highContrast: false
        )
    }
}

extension LiveTrack {
    /// A one-frame "track" for drawing a still photo with the live renderer's mask code.
    static func still(_ i: SegmentedInstance) -> LiveTrack {
        LiveTrack.make(instance: i)
    }
}
