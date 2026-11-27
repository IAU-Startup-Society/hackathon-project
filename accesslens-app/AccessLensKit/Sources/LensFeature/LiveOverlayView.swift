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

/// Core Animation renderer (docs/live-2/phases/phase-03). No per-pixel views, no SwiftUI re-layout per frame:
/// - one `CALayer` whose contents is the RGBA mask of all drawn objects at model resolution, transformed into the view
///   with the rotation-compensated projection (linear filtering gives smooth edges);
/// - one `CAShapeLayer` per style for outlines (solid red = in the path, dashed amber = possible, green = may help,
///   dashed grey = unclear / approximate);
/// - a few small label views.
/// A camera-aligned 2D overlay — not a 3D mesh, and labelled as such in the docs.
final class LiveOverlayUIView: UIView {
    var highContrast = false

    private let maskLayer = CALayer()
    private var outlineLayers: [OverlayStyle: CAShapeLayer] = [:]
    private let approximateLayer = CAShapeLayer()
    /// Objects missed in the latest inference: one faint outline, then gone (fade-out, never a stale filled mask).
    private let fadingLayer = CAShapeLayer()
    private var labels: [Int: LabelPill] = [:]
    private var approxLabels: [UUID: LabelPill] = [:]
    private var generation = -1
    private var mapSize = PixelSize(width: 1, height: 1)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        maskLayer.anchorPoint = .zero
        maskLayer.position = .zero
        maskLayer.magnificationFilter = .linear
        maskLayer.minificationFilter = .linear
        layer.addSublayer(maskLayer)
        for style in [OverlayStyle.neutral, .unknown, .positive, .potential, .obstruction] {
            let l = CAShapeLayer()
            l.fillColor = nil
            l.lineJoin = .round
            l.lineCap = .round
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
        layer.insertSublayer(fadingLayer, above: maskLayer)
        accessibilityElementsHidden = true // the summary panel carries the same information for VoiceOver
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(_ frame: LiveRenderFrame) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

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

        // Outlines, re-projected every frame so they stay on the object while the phone turns.
        var paths: [OverlayStyle: CGMutablePath] = [:]
        let w = Double(mapSize.width), h = Double(mapSize.height)
        for item in frame.items {
            let path = paths[item.style] ?? CGMutablePath()
            for loop in item.contours where loop.count > 2 {
                let pts = loop.map { frame.projection.apply(UprightPoint($0.x / w, $0.y / h)) }
                path.addLines(between: pts)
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
        fadingLayer.lineWidth = highContrast ? 2.5 : 1.5

        // Labels: at most 4, most relevant first, nudged apart vertically.
        var placed: [CGRect] = []
        var seen = Set<Int>()
        for item in frame.items.prefix(4) {
            let r = item.track.smoothedRect
            let anchor = frame.projection.apply(UprightPoint((r.x0 + r.x1) / 2, r.y0))
            let pill = labels[item.id] ?? LabelPill()
            if pill.superview == nil { addSubview(pill); labels[item.id] = pill }
            pill.configure(text: LiveText.label(item), style: item.style)
            var rect = CGRect(origin: .zero, size: pill.fittingSize(maxWidth: bounds.width * 0.7))
            rect.origin = CGPoint(x: anchor.x - rect.width / 2, y: anchor.y - rect.height - 6)
            rect.origin.x = min(max(8, rect.origin.x), bounds.width - rect.width - 8)
            rect.origin.y = min(max(safeAreaInsets.top + 52, rect.origin.y), bounds.height - rect.height - 8)
            while placed.contains(where: { $0.insetBy(dx: -2, dy: -2).intersects(rect) }) { rect.origin.y += rect.height + 4 }
            pill.frame = rect
            pill.isHidden = !(anchor.x.isFinite && anchor.y.isFinite)
            placed.append(rect)
            seen.insert(item.id)
        }
        for (id, pill) in labels where !seen.contains(id) {
            pill.removeFromSuperview()
            labels[id] = nil
        }

        // Cloud-only approximate boxes (dashed, labelled "approximate"), only while the camera barely turned.
        let approxPath = CGMutablePath()
        var seenApprox = Set<UUID>()
        for (obs, projection) in frame.approximate {
            guard let b = obs.box else { continue }
            let corners = [UprightPoint(b.x0, b.y0), UprightPoint(b.x1, b.y0), UprightPoint(b.x1, b.y1), UprightPoint(b.x0, b.y1)].map(projection.apply)
            approxPath.addLines(between: corners)
            approxPath.closeSubpath()
            let pill = approxLabels[obs.id] ?? LabelPill()
            if pill.superview == nil { addSubview(pill); approxLabels[obs.id] = pill }
            pill.configure(text: LiveText.cloudCategoryName(obs.observation.category) + " · " + L("approximate"), style: .unknown)
            var rect = CGRect(origin: .zero, size: pill.fittingSize(maxWidth: bounds.width * 0.6))
            rect.origin = CGPoint(x: min(corners[0].x, bounds.width - rect.width - 8), y: max(safeAreaInsets.top + 52, corners[0].y - rect.height - 4))
            pill.frame = rect
            seenApprox.insert(obs.id)
        }
        approximateLayer.path = approxPath
        approximateLayer.strokeColor = UIColor.white.withAlphaComponent(0.85).cgColor
        approximateLayer.lineWidth = highContrast ? 2.5 : 1.5
        for (id, pill) in approxLabels where !seenApprox.contains(id) {
            pill.removeFromSuperview()
            approxLabels[id] = nil
        }
    }

    private static func style(_ layer: CAShapeLayer, _ style: OverlayStyle, highContrast: Bool) {
        let width: CGFloat = highContrast ? 3.5 : 2.5
        switch style {
        case .obstruction:
            layer.strokeColor = UIColor.systemRed.cgColor; layer.lineWidth = width; layer.lineDashPattern = nil
        case .potential:
            layer.strokeColor = UIColor.systemOrange.cgColor; layer.lineWidth = width; layer.lineDashPattern = [8, 5]
        case .positive:
            layer.strokeColor = UIColor.systemGreen.cgColor; layer.lineWidth = width - 0.5; layer.lineDashPattern = nil
        case .unknown:
            layer.strokeColor = UIColor.white.withAlphaComponent(0.85).cgColor; layer.lineWidth = width - 0.5; layer.lineDashPattern = [3, 4]
        case .neutral:
            layer.strokeColor = UIColor.systemGray.withAlphaComponent(0.8).cgColor; layer.lineWidth = 1; layer.lineDashPattern = [2, 4]
        }
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.6
        layer.shadowRadius = 1.5
        layer.shadowOffset = .zero
    }

    /// RGBA (premultiplied) mask at model resolution: actual segmentation pixels of every drawn object.
    static func maskImage(items: [LiveRenderItem], size: PixelSize, highContrast: Bool) -> CGImage? {
        let w = size.width, h = size.height
        guard w > 1, h > 1, !items.isEmpty else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for item in items {
            let (r, g, b, a): (Double, Double, Double, Double)
            switch item.style {
            case .obstruction: (r, g, b, a) = (1.0, 0.23, 0.19, highContrast ? 0.5 : 0.4)
            case .potential: (r, g, b, a) = (1.0, 0.62, 0.04, highContrast ? 0.4 : 0.3)
            case .neutral: (r, g, b, a) = (0.6, 0.6, 0.6, 0.15)
            case .positive, .unknown: continue // outline only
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
        let data = Data(px) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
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
