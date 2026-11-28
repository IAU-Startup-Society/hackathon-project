import UIKit

/// The picture of a fixture 360° node (`TourImageSource.samplePanorama`): a synthetic 2:1 equirectangular TEST PATTERN
/// drawn on the device — a yaw/pitch grid, compass letters, degree labels and the burned-in text "TEST PATTERN". It is
/// deliberately not a realistic scene (the project has no 360° camera; a fake panorama must never pass for a place).
///
/// It also checks the viewer: the text must read left to right (no mirror image), "N" (heading 0) sits at yaw
/// `northOffsetDeg`, "E" 90° to its right, and the yaw/pitch labels match the hotspot maths in `PanoramaGeometry`.
enum PanoramaTestPattern {
    static let size = CGSize(width: 4096, height: 2048)
    static let burnedInText = "TEST PATTERN · not a photo · TEST DESENİ · fotoğraf değil"

    /// Renders off the main thread (≈ 32 MiB bitmap).
    static func image(index: Int, northOffsetDeg: Double) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            render(index: index, northOffsetDeg: northOffsetDeg, size: size)
        }.value
    }

    static func render(index: Int, northOffsetDeg: Double, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            draw(index: index, northOffsetDeg: northOffsetDeg, in: context.cgContext, size: size)
        }
    }

    private static let variantLetters = ["A", "B", "C", "D"]

    static func variantLetter(_ index: Int) -> String {
        variantLetters[((index % variantLetters.count) + variantLetters.count) % variantLetters.count]
    }

    /// Image x for a yaw (degrees, 0 = centre, positive right) and y for a pitch (positive up).
    static func x(yaw: Double, width: CGFloat) -> CGFloat { CGFloat(0.5 + yaw / 360) * width }
    static func y(pitch: Double, height: CGFloat) -> CGFloat { CGFloat(0.5 - pitch / 180) * height }

    static func draw(index: Int, northOffsetDeg: Double, in cg: CGContext, size: CGSize) {
        let w = size.width, h = size.height
        let unit = w / 4096 // line widths and fonts scale with the bitmap
        let tint: UIColor = index % 2 == 0
            ? UIColor(red: 0.84, green: 0.89, blue: 0.95, alpha: 1)
            : UIColor(red: 0.86, green: 0.93, blue: 0.86, alpha: 1)
        let floor = UIColor(red: 0.85, green: 0.83, blue: 0.78, alpha: 1)
        let ink = UIColor(white: 0.12, alpha: 1)

        // Sky half / floor half, so up and down are obvious at a glance.
        cg.setFillColor(tint.cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: w, height: h / 2))
        cg.setFillColor(floor.cgColor)
        cg.fill(CGRect(x: 0, y: h / 2, width: w, height: h / 2))

        // Grid: every 15° thin, every 30° (yaw) / 30° (pitch) thicker; yaw 0 and the horizon thickest.
        func line(from a: CGPoint, to b: CGPoint, width: CGFloat, color: UIColor) {
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(width)
            cg.move(to: a)
            cg.addLine(to: b)
            cg.strokePath()
        }
        for yaw in stride(from: -180.0, through: 180.0, by: 15) {
            let lx = x(yaw: yaw, width: w)
            let major = Int(yaw) % 30 == 0
            line(from: CGPoint(x: lx, y: 0), to: CGPoint(x: lx, y: h),
                 width: (yaw == 0 ? 8 : major ? 4 : 2) * unit,
                 color: ink.withAlphaComponent(yaw == 0 ? 0.9 : major ? 0.55 : 0.3))
        }
        for pitch in stride(from: -75.0, through: 75.0, by: 15) {
            let ly = y(pitch: pitch, height: h)
            let major = Int(pitch) % 30 == 0
            line(from: CGPoint(x: 0, y: ly), to: CGPoint(x: w, y: ly),
                 width: (pitch == 0 ? 10 : major ? 4 : 2) * unit,
                 color: ink.withAlphaComponent(pitch == 0 ? 0.9 : major ? 0.55 : 0.3))
        }

        // Text helpers: centred, on a light plate, repeated one image width left and right so labels wrap at ±180°.
        func label(_ text: String, yaw: Double, pitch: Double, fontSize: CGFloat, weight: UIFont.Weight = .bold) {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize * unit, weight: weight),
                .foregroundColor: ink,
            ]
            let string = NSAttributedString(string: text, attributes: attributes)
            let textSize = string.size()
            let centre = CGPoint(x: x(yaw: yaw, width: w), y: y(pitch: pitch, height: h))
            for shift in [-w, 0, w] {
                let origin = CGPoint(x: centre.x + shift - textSize.width / 2, y: centre.y - textSize.height / 2)
                let plate = CGRect(origin: origin, size: textSize).insetBy(dx: -14 * unit, dy: -6 * unit)
                guard plate.maxX >= 0, plate.minX <= w else { continue }
                cg.setFillColor(UIColor.white.withAlphaComponent(0.8).cgColor)
                cg.addPath(UIBezierPath(roundedRect: plate, cornerRadius: 10 * unit).cgPath)
                cg.fillPath()
                UIGraphicsPushContext(cg)
                string.draw(at: origin)
                UIGraphicsPopContext()
            }
        }

        let letter = variantLetter(index)
        // Compass letters: heading h lies at yaw h + northOffset.
        for (heading, name) in [(0.0, "N"), (90.0, "E"), (180.0, "S"), (270.0, "W")] {
            let yaw = PanoramaGeometry.wrapYaw(heading + northOffsetDeg)
            label("TEST PATTERN \(letter) · \(name)", yaw: yaw, pitch: 7, fontSize: 96)
        }
        // Yaw degrees just below the horizon, every 30°.
        for yaw in stride(from: -150.0, through: 180.0, by: 30) {
            let text = yaw == 0 ? "yaw 0°" : yaw == 180 ? "yaw ±180°" : String(format: "yaw %+.0f°", yaw)
            label(text, yaw: yaw, pitch: -5, fontSize: 52, weight: .semibold)
        }
        // Pitch degrees up the yaw 0 and yaw 180 columns.
        for yaw in [0.0, 180.0] {
            for pitch in [-60.0, -30.0, 30.0, 60.0] {
                label(String(format: "pitch %+.0f°", pitch), yaw: yaw, pitch: pitch, fontSize: 48, weight: .semibold)
            }
        }
        // The burned-in disclaimer between the horizon and +30°, twice around (each copy spans ≈ 115° of yaw).
        for yaw in [-90.0, 90.0] {
            label(burnedInText, yaw: yaw, pitch: 20, fontSize: 40, weight: .semibold)
        }
    }
}
