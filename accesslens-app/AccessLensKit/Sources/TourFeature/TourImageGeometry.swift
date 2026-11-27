import CoreGraphics

/// Pure maths for the photo walkthrough (09 §6.2): the node image is aspect-fitted into the stage, and hotspot /
/// link positions are converted between normalised image coordinates (x right, y down, 0…1 of the upright image)
/// and stage coordinates through the fitted image rectangle. Recomputed whenever the stage size changes
/// (rotation, Dynamic Type changing the bars around the stage, split view).
public enum TourImageGeometry {
    /// The largest rectangle with the image's aspect ratio that fits in `container`, centred.
    /// Returns `.zero` for an empty container or image.
    public static func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (container.width - size.width) / 2,
            y: (container.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    /// Normalised image point → stage point. Inputs outside 0…1 are clamped (the contract allows only 0…1).
    public static func viewPoint(normalized: CGPoint, in fitted: CGRect) -> CGPoint {
        CGPoint(
            x: fitted.minX + clamp01(normalized.x) * fitted.width,
            y: fitted.minY + clamp01(normalized.y) * fitted.height
        )
    }

    /// Stage point → normalised image point, or nil when the point is outside the image (letterbox bars).
    public static func normalizedPoint(viewPoint: CGPoint, in fitted: CGRect) -> CGPoint? {
        guard fitted.width > 0, fitted.height > 0,
              viewPoint.x >= fitted.minX, viewPoint.x <= fitted.maxX,
              viewPoint.y >= fitted.minY, viewPoint.y <= fitted.maxY
        else { return nil }
        return CGPoint(x: (viewPoint.x - fitted.minX) / fitted.width, y: (viewPoint.y - fitted.minY) / fitted.height)
    }

    /// Moves the centre of an element of `elementSize` so the whole element stays inside `bounds`
    /// (a hotspot at the very edge of a photo must still be a full 44 × 44 pt target).
    public static func clampedCenter(_ center: CGPoint, elementSize: CGSize, in bounds: CGRect) -> CGPoint {
        let halfW = min(elementSize.width / 2, bounds.width / 2)
        let halfH = min(elementSize.height / 2, bounds.height / 2)
        return CGPoint(
            x: min(max(center.x, bounds.minX + halfW), bounds.maxX - halfW),
            y: min(max(center.y, bounds.minY + halfH), bounds.maxY - halfH)
        )
    }

    private static func clamp01(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }
}
