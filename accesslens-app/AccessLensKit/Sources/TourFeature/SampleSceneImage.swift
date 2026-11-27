import SwiftUI

/// A neutral drawing used as the picture of a fixture tour stop: a few flat shapes (floor, walls, a door, a bench,
/// a corridor in perspective) and the burned-in text "SAMPLE IMAGE · ÖRNEK GÖRÜNTÜ". Drawn on the device, so the
/// fixture ships no photos or binary assets and can never be mistaken for a real place or show a person.
struct SampleSceneImage: View {
    let index: Int

    static let burnedInText = "SAMPLE IMAGE · ÖRNEK GÖRÜNTÜ"

    var body: some View {
        Canvas { context, size in
            Self.draw(index: index, in: &context, size: size)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(TourStrings.sampleImageDescription))
        .accessibilityAddTraits(.isImage)
    }

    private static let wall = Color(red: 0.80, green: 0.82, blue: 0.80)
    private static let wallDark = Color(red: 0.66, green: 0.70, blue: 0.68)
    private static let floor = Color(red: 0.56, green: 0.60, blue: 0.58)
    private static let detail = Color(red: 0.36, green: 0.40, blue: 0.38)
    private static let sky = Color(red: 0.86, green: 0.90, blue: 0.92)

    static func draw(index: Int, in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        func rect(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat) -> CGRect {
            CGRect(x: x * w, y: y * h, width: rw * w, height: rh * h)
        }
        switch index % 3 {
        case 0: // Entrance: facade, door, two steps.
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(sky))
            context.fill(Path(rect(0.1, 0.15, 0.8, 0.65)), with: .color(wall))
            context.fill(Path(rect(0.4, 0.28, 0.2, 0.42)), with: .color(detail))
            context.fill(Path(rect(0.42, 0.30, 0.16, 0.38)), with: .color(wallDark))
            context.fill(Path(rect(0, 0.8, 1, 0.2)), with: .color(floor))
            context.fill(Path(rect(0.3, 0.74, 0.4, 0.06)), with: .color(wallDark))
            context.fill(Path(rect(0.25, 0.8, 0.5, 0.06)), with: .color(detail.opacity(0.6)))
        case 1: // Lobby: back wall, floor, bench, desk.
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(wall))
            context.fill(Path(rect(0, 0.62, 1, 0.38)), with: .color(floor))
            context.fill(Path(rect(0.1, 0.64, 0.25, 0.06)), with: .color(detail))
            context.fill(Path(rect(0.12, 0.7, 0.03, 0.06)), with: .color(detail))
            context.fill(Path(rect(0.3, 0.7, 0.03, 0.06)), with: .color(detail))
            context.fill(Path(rect(0.62, 0.42, 0.28, 0.2)), with: .color(wallDark))
            context.fill(Path(rect(0.62, 0.40, 0.28, 0.03)), with: .color(detail))
        default: // Corridor in perspective (portrait).
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(wall))
            var floorPath = Path()
            floorPath.move(to: CGPoint(x: 0, y: h))
            floorPath.addLine(to: CGPoint(x: w, y: h))
            floorPath.addLine(to: CGPoint(x: 0.62 * w, y: 0.55 * h))
            floorPath.addLine(to: CGPoint(x: 0.38 * w, y: 0.55 * h))
            floorPath.closeSubpath()
            context.fill(floorPath, with: .color(floor))
            context.fill(Path(rect(0.38, 0.32, 0.24, 0.23)), with: .color(wallDark))
            var lines = Path()
            lines.move(to: CGPoint(x: 0, y: 0)); lines.addLine(to: CGPoint(x: 0.38 * w, y: 0.32 * h))
            lines.move(to: CGPoint(x: w, y: 0)); lines.addLine(to: CGPoint(x: 0.62 * w, y: 0.32 * h))
            context.stroke(lines, with: .color(detail), lineWidth: max(1, w * 0.004))
            context.fill(Path(rect(0.66, 0.46, 0.12, 0.12)), with: .color(detail))
        }
        // Burned-in label: part of the picture itself, so a screenshot can never pass for a real photo.
        let fontSize = max(10, min(w, h) * 0.055)
        let label = context.resolve(
            Text(burnedInText).font(.system(size: fontSize, weight: .bold)).foregroundStyle(Color.black.opacity(0.72))
        )
        let band = rect(0, 0.02, 1, 0.1)
        context.fill(Path(band), with: .color(.white.opacity(0.7)))
        context.draw(label, at: CGPoint(x: band.midX, y: band.midY), anchor: .center)
    }
}

#Preview {
    VStack {
        SampleSceneImage(index: 0).aspectRatio(4 / 3, contentMode: .fit)
        SampleSceneImage(index: 2).aspectRatio(3 / 4, contentMode: .fit)
    }
}
