import DesignSystem
import simd
import SpatialKit
import SwiftUI
import UIKit

/// Hosts the live overlay on top of the ARView (same frame, same coordinate space).
struct LiveOverlay: UIViewRepresentable {
    let pipeline: LiveVisionPipeline
    var highContrast = false

    func makeUIView(context: Context) -> LiveOverlayUIView {
        let view = LiveOverlayUIView()
        pipeline.renderTick = { [weak view] frame in view?.apply(frame) }
        return view
    }

    func updateUIView(_ view: LiveOverlayUIView, context: Context) {
        view.highContrast = highContrast || UIAccessibility.isDarkerSystemColorsEnabled
        pipeline.renderTick = { [weak view] frame in view?.apply(frame) }
    }

    static func dismantleUIView(_ view: LiveOverlayUIView, coordinator: ()) {}
}

/// Core Animation renderer — path first (docs/path-first/03 §3, founder feedback 2026-11-28: "one general indicator
/// instead of painting the whole area"). By default it draws only:
/// - the **observed candidate passage** as one thin dashed line on the floor (world-anchored, re-projected every AR
///   frame), ending in a short stop bar whose colour/shape says why it stops;
/// - at most **one** relevant object: a line along where it meets the floor, plus a short name.
/// No filled masks, no outlines of furniture beside the passage, no cloud boxes. The developer view
/// ("Show objects outside the path") still draws masks, outlines and approximate cloud boxes for diagnosis.
final class LiveOverlayUIView: UIView {
    var highContrast = false

    // Path first (default).
    private let passageGlow = CAShapeLayer()
    private let passageLine = CAShapeLayer()
    private let endBar = CAShapeLayer()
    private let footprintLayer = CAShapeLayer()
    private let footprintPotential = CAShapeLayer()
    private let label = LabelPill()
    // Developer view.
    private let maskLayer = CALayer()
    private var outlineLayers: [OverlayStyle: CAShapeLayer] = [:]
    private let approximateLayer = CAShapeLayer()
    private let fadingLayer = CAShapeLayer()
    private var generation = -1
    private var mapSize = PixelSize(width: 1, height: 1)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        maskLayer.anchorPoint = .zero
        maskLayer.position = .zero
        maskLayer.magnificationFilter = .linear
        layer.addSublayer(maskLayer)
        for style in [OverlayStyle.neutral, .unknown, .positive, .potential, .obstruction] {
            let l = CAShapeLayer()
            l.fillColor = nil
            l.lineJoin = .round
            layer.addSublayer(l)
            outlineLayers[style] = l
        }
        approximateLayer.fillColor = nil
        approximateLayer.lineDashPattern = [6, 5]
        layer.addSublayer(approximateLayer)
        fadingLayer.fillColor = nil
        fadingLayer.lineDashPattern = [4, 4]
        fadingLayer.strokeColor = UIColor.white.cgColor
        fadingLayer.opacity = 0.35
        layer.addSublayer(fadingLayer)

        let lime = UIColor(Color.al.brand)
        for l in [passageGlow, passageLine, endBar, footprintLayer, footprintPotential] {
            l.fillColor = nil
            l.lineCap = .round
            l.lineJoin = .round
            l.shadowColor = UIColor.black.cgColor
            l.shadowOpacity = 0.5
            l.shadowRadius = 2
            l.shadowOffset = .zero
            layer.addSublayer(l)
        }
        passageGlow.strokeColor = lime.withAlphaComponent(0.22).cgColor
        passageGlow.shadowOpacity = 0
        passageLine.strokeColor = lime.cgColor
        passageLine.lineDashPattern = [10, 9]
        footprintLayer.strokeColor = UIColor.systemRed.cgColor
        footprintPotential.strokeColor = UIColor.systemOrange.cgColor
        footprintPotential.lineDashPattern = [6, 5]
        label.isHidden = true
        addSubview(label)
        accessibilityElementsHidden = true // the bottom card carries the same information for VoiceOver
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(_ frame: LiveRenderFrame) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        drawPassage(frame)
        drawRelevantObject(frame)
        drawDiagnostics(frame)
    }

    // MARK: Passage — one line on the floor

    private func drawPassage(_ frame: LiveRenderFrame) {
        guard let p = frame.passage.passage, let ground = frame.ground, p.points.count > 1 else {
            passageLine.path = nil; passageGlow.path = nil; endBar.path = nil
            return
        }
        let line = CGMutablePath()
        for piece in ground.projectPolyline(p.points) { line.addLines(between: piece) }
        passageLine.path = line
        passageGlow.path = line
        passageLine.lineWidth = highContrast ? 5 : 3.5
        passageGlow.lineWidth = highContrast ? 18 : 14

        // Stop bar across the end, as wide as the analysis width.
        let n = p.points.count
        let a = p.points[n - 2], b = p.points[n - 1]
        var d = SIMD3<Float>(b.x - a.x, 0, b.z - a.z)
        let len = simd_length(d)
        d = len > 1e-4 ? d / len : SIMD3(0, 0, -1)
        let right = SIMD3<Float>(-d.z, 0, d.x)
        let h = p.halfWidths.last ?? 0.45
        let bar = CGMutablePath()
        for piece in ground.projectPolyline([b - right * h, b + right * h]) { bar.addLines(between: piece) }
        endBar.path = bar
        endBar.lineWidth = highContrast ? 5 : 4
        switch p.end {
        case .notObservedFurther, .rangeLimit:
            endBar.strokeColor = UIColor.white.withAlphaComponent(0.8).cgColor; endBar.lineDashPattern = [3, 5]
        case .obstacle, .person, .levelChange:
            endBar.strokeColor = UIColor.systemRed.cgColor; endBar.lineDashPattern = nil
        case .doorway, .narrowing:
            endBar.strokeColor = UIColor.systemOrange.cgColor; endBar.lineDashPattern = [8, 4]
        }
    }

    // MARK: One relevant object — where it meets the floor

    private func drawRelevantObject(_ frame: LiveRenderFrame) {
        let relevant = frame.items.first { $0.style == .obstruction || $0.style == .potential }
        guard let item = relevant else {
            footprintLayer.path = nil; footprintPotential.path = nil; label.isHidden = true
            return
        }
        let f = item.track.instance.footprint
        let l = frame.projection.apply(f.left), r = frame.projection.apply(f.right)
        guard l.x.isFinite, l.y.isFinite, r.x.isFinite, r.y.isFinite else { label.isHidden = true; return }
        let path = CGMutablePath()
        path.addLines(between: [l, r])
        let solid = item.style == .obstruction
        footprintLayer.path = solid ? path : nil
        footprintPotential.path = solid ? nil : path
        footprintLayer.lineWidth = highContrast ? 6 : 5
        footprintPotential.lineWidth = highContrast ? 5 : 4

        label.configure(text: LiveText.name(item.track), style: item.style)
        var rect = CGRect(origin: .zero, size: label.fittingSize(maxWidth: bounds.width * 0.5))
        rect.origin = CGPoint(x: (l.x + r.x) / 2 - rect.width / 2, y: max(l.y, r.y) + 8)
        rect.origin.x = min(max(12, rect.origin.x), bounds.width - rect.width - 12)
        rect.origin.y = min(max(safeAreaInsets.top + 64, rect.origin.y), bounds.height * 0.62)
        label.frame = rect
        label.isHidden = false
    }

    // MARK: Developer view (masks, outlines, cloud boxes)

    private func drawDiagnostics(_ frame: LiveRenderFrame) {
        guard frame.diagnostic else {
            maskLayer.contents = nil
            for l in outlineLayers.values { l.path = nil }
            fadingLayer.path = nil
            approximateLayer.path = nil
            generation = -1
            return
        }
        if frame.generation != generation {
            generation = frame.generation
            mapSize = frame.mapSize
            maskLayer.contents = Self.maskImage(items: frame.items, size: frame.mapSize, highContrast: highContrast)
            maskLayer.bounds = CGRect(x: 0, y: 0, width: frame.mapSize.width, height: frame.mapSize.height)
        }
        let c = frame.projection.caTransformComponents(contentSize: CGSize(width: mapSize.width, height: mapSize.height))
        maskLayer.transform = CATransform3D(
            m11: c[0], m12: c[1], m13: c[2], m14: c[3], m21: c[4], m22: c[5], m23: c[6], m24: c[7],
            m31: c[8], m32: c[9], m33: c[10], m34: c[11], m41: c[12], m42: c[13], m43: c[14], m44: c[15]
        )
        var paths: [OverlayStyle: CGMutablePath] = [:]
        let w = Double(mapSize.width), h = Double(mapSize.height)
        for item in frame.items {
            let path = paths[item.style] ?? CGMutablePath()
            for loop in item.contours where loop.count > 2 {
                path.addLines(between: loop.map { frame.projection.apply(UprightPoint($0.x / w, $0.y / h)) })
                path.closeSubpath()
            }
            paths[item.style] = path
        }
        for (style, layer) in outlineLayers {
            layer.path = paths[style]
            Self.style(layer, style, highContrast: highContrast)
        }
        let fadePath = CGMutablePath()
        for (item, projection) in frame.fading {
            for loop in item.contours where loop.count > 2 {
                fadePath.addLines(between: loop.map { projection.apply(UprightPoint($0.x / w, $0.y / h)) })
                fadePath.closeSubpath()
            }
        }
        fadingLayer.path = fadePath
        let approxPath = CGMutablePath()
        for (obs, projection) in frame.approximate {
            guard let b = obs.box else { continue }
            approxPath.addLines(between: [UprightPoint(b.x0, b.y0), UprightPoint(b.x1, b.y0), UprightPoint(b.x1, b.y1), UprightPoint(b.x0, b.y1)].map(projection.apply))
            approxPath.closeSubpath()
        }
        approximateLayer.path = approxPath
        approximateLayer.strokeColor = UIColor.white.withAlphaComponent(0.85).cgColor
        approximateLayer.lineWidth = 1.5
    }

    private static func style(_ layer: CAShapeLayer, _ style: OverlayStyle, highContrast: Bool) {
        let width: CGFloat = highContrast ? 3 : 2
        switch style {
        case .obstruction:
            layer.strokeColor = UIColor.systemRed.cgColor; layer.lineWidth = width; layer.lineDashPattern = nil
        case .potential:
            layer.strokeColor = UIColor.systemOrange.cgColor; layer.lineWidth = width; layer.lineDashPattern = [8, 5]
        case .positive:
            layer.strokeColor = UIColor.systemGreen.cgColor; layer.lineWidth = width; layer.lineDashPattern = nil
        case .unknown:
            layer.strokeColor = UIColor.white.withAlphaComponent(0.85).cgColor; layer.lineWidth = width; layer.lineDashPattern = [3, 4]
        case .neutral:
            layer.strokeColor = UIColor.systemGray.withAlphaComponent(0.8).cgColor; layer.lineWidth = 1; layer.lineDashPattern = [2, 4]
        }
    }

    /// RGBA (premultiplied) mask at model resolution (developer view only).
    static func maskImage(items: [LiveRenderItem], size: PixelSize, highContrast: Bool) -> CGImage? {
        let w = size.width, h = size.height
        guard w > 1, h > 1, !items.isEmpty else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for item in items {
            let (r, g, b, a): (Double, Double, Double, Double)
            switch item.style {
            case .obstruction: (r, g, b, a) = (1.0, 0.23, 0.19, 0.3)
            case .potential: (r, g, b, a) = (1.0, 0.62, 0.04, 0.25)
            case .neutral: (r, g, b, a) = (0.6, 0.6, 0.6, 0.15)
            case .positive, .unknown: continue
            }
            let m = item.track.instance.mask
            guard m.mapWidth == w, m.mapHeight == h else { continue }
            for y in m.minY...m.maxY {
                let row = (y - m.minY) * m.boxWidth
                for x in m.minX...m.maxX where m.bits[row + x - m.minX] != 0 {
                    let i = (y * w + x) * 4
                    px[i] = UInt8(r * a * 255); px[i + 1] = UInt8(g * a * 255); px[i + 2] = UInt8(b * a * 255); px[i + 3] = UInt8(a * 255)
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

/// Small label next to an object: icon + text, dark capsule (colour is never the only cue).
final class LabelPill: UIView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.black.withAlphaComponent(0.72)
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        label.numberOfLines = 2
        label.adjustsFontForContentSizeCategory = true
        label.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 12, weight: .semibold), maximumPointSize: 20)
        label.textColor = .white
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(text: String, style: OverlayStyle) {
        let symbol: String, tint: UIColor
        switch style {
        case .obstruction: symbol = "exclamationmark.triangle.fill"; tint = .systemRed
        case .potential: symbol = "exclamationmark.circle"; tint = .systemOrange
        case .positive: symbol = "checkmark.circle"; tint = .systemGreen
        case .unknown, .neutral: symbol = "questionmark.circle"; tint = .white
        }
        let s = NSMutableAttributedString()
        if let img = UIImage(systemName: symbol)?.withTintColor(tint, renderingMode: .alwaysOriginal) {
            s.append(NSAttributedString(attachment: NSTextAttachment(image: img)))
            s.append(NSAttributedString(string: " "))
        }
        s.append(NSAttributedString(string: text))
        label.attributedText = s
    }

    func fittingSize(maxWidth: CGFloat) -> CGSize {
        let size = label.sizeThatFits(CGSize(width: maxWidth - 16, height: .greatestFiniteMagnitude))
        return CGSize(width: min(maxWidth, size.width + 16), height: size.height + 8)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 8, dy: 4)
    }
}
