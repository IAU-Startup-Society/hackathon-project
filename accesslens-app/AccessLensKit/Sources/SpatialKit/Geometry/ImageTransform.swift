import Foundation

/// Size in whole pixels.
public struct PixelSize: Sendable, Hashable, Codable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var longEdge: Int { max(width, height) }
    public var transposed: PixelSize { PixelSize(width: height, height: width) }
}

/// A 2D point in image space (pixels or normalised 0…1, depending on context). Image y grows downward.
public typealias ImagePoint = SIMD2<Double>

/// The exact transform between `ARFrame.capturedImage` (sensor pixels) and the uploaded upright image:
/// rotate by `orientation`, then scale each axis to `uploadSize` (09 §3.2 step 3, §3.3 step 1).
///
/// All coordinates are continuous (pixel edges at integers, origin top-left). Because the encoder scales each axis
/// to exactly `uploadSize`, normalised upright coordinates equal normalised rotated-sensor coordinates — the scale
/// factor only matters for upright *pixel* coordinates.
public struct ImageTransform: Sendable, Hashable, Codable {
    public var orientation: FrameOrientation
    /// Size of `ARFrame.capturedImage`, the space the intrinsics refer to.
    public var sensorSize: PixelSize
    /// Size of the uploaded upright JPEG (`FrameMeta.imageWidth/Height`).
    public var uploadSize: PixelSize

    public init(orientation: FrameOrientation, sensorSize: PixelSize, uploadSize: PixelSize) {
        self.orientation = orientation
        self.sensorSize = sensorSize
        self.uploadSize = uploadSize
    }

    /// The transform the keyframe encoder uses: rotate, then downscale so the long edge is ≤ `maxLongEdge`
    /// (never upscale). Dimensions are rounded to whole pixels.
    public static func forUpload(
        sensorSize: PixelSize,
        orientation: FrameOrientation,
        maxLongEdge: Int = SpatialKit.keyframeMaxLongEdge
    ) -> ImageTransform {
        let rotated = orientation.swapsAxes ? sensorSize.transposed : sensorSize
        let scale = min(1.0, Double(maxLongEdge) / Double(max(rotated.longEdge, 1)))
        let upload = PixelSize(
            width: max(1, Int((Double(rotated.width) * scale).rounded())),
            height: max(1, Int((Double(rotated.height) * scale).rounded()))
        )
        return ImageTransform(orientation: orientation, sensorSize: sensorSize, uploadSize: upload)
    }

    /// The sensor size after rotation only (before scaling).
    public var rotatedSensorSize: PixelSize { orientation.swapsAxes ? sensorSize.transposed : sensorSize }

    /// Upload pixels per rotated-sensor pixel (≈ `uploadSize.longEdge / sensorSize.longEdge`).
    public var scale: Double { Double(uploadSize.longEdge) / Double(max(rotatedSensorSize.longEdge, 1)) }

    // MARK: Normalised upright ↔ normalised sensor

    /// Inverse of the capture rotation in normalised coordinates: upright `(x, y)` → sensor `(s, t)` in 0…1.
    public func normalizedSensor(fromNormalizedUpright p: ImagePoint) -> ImagePoint {
        let x = p.x, y = p.y
        switch orientation {
        case .up: return ImagePoint(x, y)
        case .right: return ImagePoint(y, 1 - x)      // upright was rotated 90° CW
        case .down: return ImagePoint(1 - x, 1 - y)
        case .left: return ImagePoint(1 - y, x)       // upright was rotated 90° CCW
        }
    }

    /// The capture rotation in normalised coordinates: sensor `(s, t)` → upright `(x, y)` in 0…1.
    public func normalizedUpright(fromNormalizedSensor q: ImagePoint) -> ImagePoint {
        let s = q.x, t = q.y
        switch orientation {
        case .up: return ImagePoint(s, t)
        case .right: return ImagePoint(1 - t, s)
        case .down: return ImagePoint(1 - s, 1 - t)
        case .left: return ImagePoint(t, 1 - s)
        }
    }

    // MARK: Pixels

    /// Normalised upright point (region hints, 06 §6) → sensor pixel. For `.right`: `(xu, yu) → (yu·Ws, (1−xu)·Hs)`.
    public func sensorPixel(fromNormalizedUpright p: ImagePoint) -> ImagePoint {
        let q = normalizedSensor(fromNormalizedUpright: p)
        return ImagePoint(q.x * Double(sensorSize.width), q.y * Double(sensorSize.height))
    }

    /// Sensor pixel → normalised upright point.
    public func normalizedUpright(fromSensorPixel u: ImagePoint) -> ImagePoint {
        normalizedUpright(fromNormalizedSensor: ImagePoint(u.x / Double(sensorSize.width), u.y / Double(sensorSize.height)))
    }

    /// Sensor pixel → pixel in the uploaded upright image (rotation, then scale).
    public func uploadPixel(fromSensorPixel u: ImagePoint) -> ImagePoint {
        let n = normalizedUpright(fromSensorPixel: u)
        return ImagePoint(n.x * Double(uploadSize.width), n.y * Double(uploadSize.height))
    }

    /// Pixel in the uploaded upright image → sensor pixel (inverse scale, then inverse rotation).
    public func sensorPixel(fromUploadPixel p: ImagePoint) -> ImagePoint {
        sensorPixel(fromNormalizedUpright: ImagePoint(p.x / Double(uploadSize.width), p.y / Double(uploadSize.height)))
    }
}
