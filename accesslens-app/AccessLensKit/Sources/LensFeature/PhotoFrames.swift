import Domain
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Photo-mode frames (09 §5, P02-T16): any picked or captured image → upright JPEG, long edge ≤ 1536 px, quality
/// 0.8, **no metadata** (no EXIF/GPS/TIFF/XMP; 10 §6). SpatialKit's encoder works on `CVPixelBuffer`s from ARKit and
/// is internal, so photo mode has its own ImageIO path with the same rules.
public enum PhotoFrameEncoder {
    public static let maxLongEdge = 1536
    public static let quality = 0.8

    public enum EncodeError: Error { case unreadable, encode }

    public struct Encoded: Sendable {
        public var jpeg: Data
        public var width: Int
        public var height: Int
    }

    /// Decodes `data` (JPEG, PNG, HEIC …), applies its EXIF orientation, downsizes and re-encodes without metadata.
    public static func encode(imageData data: Data) throws -> Encoded {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw EncodeError.unreadable
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // upright
            kCGImageSourceThumbnailMaxPixelSize: maxLongEdge,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw EncodeError.unreadable }
        return try encode(cgImage: image)
    }

    public static func encode(cgImage image: CGImage) throws -> Encoded {
        var image = image
        if max(image.width, image.height) > maxLongEdge, let scaled = downscale(image) { image = scaled }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw EncodeError.encode }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest), let stripped = stripMetadata(out as Data) else { throw EncodeError.encode }
        return Encoded(jpeg: stripped, width: image.width, height: image.height)
    }

    private static func downscale(_ image: CGImage) -> CGImage? {
        let scale = Double(maxLongEdge) / Double(max(image.width, image.height))
        let w = max(1, Int((Double(image.width) * scale).rounded())), h = max(1, Int((Double(image.height) * scale).rounded()))
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    /// Drops APP1 (Exif/XMP), APP13 (IPTC) and COM segments that ImageIO writes even without properties.
    static func stripMetadata(_ jpeg: Data) -> Data? {
        let bytes = [UInt8](jpeg)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var out = Data([0xFF, 0xD8])
        out.reserveCapacity(bytes.count)
        var i = 2
        while i + 4 <= bytes.count {
            guard bytes[i] == 0xFF else { return nil }
            let marker = bytes[i + 1]
            if marker == 0xDA {
                out.append(contentsOf: bytes[i...])
                return out
            }
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            guard length >= 2, i + 2 + length <= bytes.count else { return nil }
            if !(marker == 0xE1 || marker == 0xED || marker == 0xFE) { out.append(contentsOf: bytes[i..<(i + 2 + length)]) }
            i += 2 + length
        }
        return nil
    }

    /// Upload for an encoded photo: upright already, so `orientation = up`, no AR fields.
    public static func frame(_ encoded: Encoded, capturedAt: Date = .now) -> CapturedFrame {
        CapturedFrame(
            upload: FrameUpload(
                jpeg: encoded.jpeg,
                meta: FrameMetadata(clientFrameId: UUID(), capturedAt: capturedAt, orientation: "up", imageWidth: encoded.width, imageHeight: encoded.height)
            ),
            keyframeId: nil
        )
    }
}

/// Synthetic fixture scenes for the Simulator development path (09 §5): drawn in code, no real place, no people.
/// Boxes of the server's fixture provider and `LensFixtures.entranceAnalysis` line up with the drawing.
public enum FixtureScene: String, CaseIterable, Identifiable, Sendable {
    case entrance
    case corridor

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .entrance: L("Synthetic entrance with steps")
        case .corridor: L("Synthetic corridor with a ramp")
        }
    }

    public static let size = CGSize(width: 1080, height: 1440)

    @MainActor
    public func render() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: Self.size, format: format).image { context in
            let c = context.cgContext
            let w = Self.size.width, h = Self.size.height
            func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> CGRect {
                CGRect(x: x0 * w, y: y0 * h, width: (x1 - x0) * w, height: (y1 - y0) * h)
            }
            switch self {
            case .entrance:
                UIColor(red: 0.78, green: 0.84, blue: 0.90, alpha: 1).setFill(); c.fill(rect(0, 0, 1, 0.42))
                UIColor(red: 0.72, green: 0.66, blue: 0.58, alpha: 1).setFill(); c.fill(rect(0.18, 0.04, 0.90, 0.42)) // facade
                UIColor(red: 0.30, green: 0.36, blue: 0.44, alpha: 1).setFill(); c.fill(rect(0.42, 0.10, 0.66, 0.42)) // door
                UIColor(red: 0.85, green: 0.85, blue: 0.80, alpha: 1).setFill(); c.fill(rect(0.535, 0.12, 0.545, 0.40))
                UIColor(red: 0.58, green: 0.58, blue: 0.56, alpha: 1).setFill(); c.fill(rect(0, 0.42, 1, 1)) // ground
                for i in 0..<4 { // four steps from y 0.42 to 0.97
                    let y0 = 0.42 + Double(i) * 0.1375
                    let shade = 0.80 - Double(i) * 0.06
                    UIColor(white: shade, alpha: 1).setFill()
                    c.fill(rect(0.31 - Double(i) * 0.0, y0, 0.78, y0 + 0.1375))
                    UIColor(white: 0.35, alpha: 1).setFill()
                    c.fill(rect(0.31, y0 + 0.125, 0.78, y0 + 0.1375))
                }
                UIColor(red: 0.20, green: 0.22, blue: 0.25, alpha: 1).setStroke()
                c.setLineWidth(14)
                c.move(to: CGPoint(x: 0.29 * w, y: 0.38 * h)); c.addLine(to: CGPoint(x: 0.29 * w, y: 0.95 * h))
                c.strokePath()
                c.setLineWidth(10)
                c.move(to: CGPoint(x: 0.27 * w, y: 0.40 * h)); c.addLine(to: CGPoint(x: 0.31 * w, y: 0.82 * h))
                c.strokePath()
            case .corridor:
                UIColor(red: 0.88, green: 0.87, blue: 0.83, alpha: 1).setFill(); c.fill(rect(0, 0, 1, 1))
                UIColor(red: 0.70, green: 0.70, blue: 0.68, alpha: 1).setFill(); c.fill(rect(0, 0.55, 1, 1)) // floor
                UIColor(red: 0.55, green: 0.60, blue: 0.62, alpha: 1).setFill()
                c.move(to: CGPoint(x: 0.20 * w, y: 0.95 * h)); c.addLine(to: CGPoint(x: 0.80 * w, y: 0.95 * h))
                c.addLine(to: CGPoint(x: 0.62 * w, y: 0.60 * h)); c.addLine(to: CGPoint(x: 0.38 * w, y: 0.60 * h))
                c.closePath(); c.fillPath() // ramp
                UIColor(red: 0.30, green: 0.36, blue: 0.44, alpha: 1).setFill(); c.fill(rect(0.40, 0.25, 0.60, 0.60)) // door at the end
            }
            let label = L("Synthetic demo image") as NSString
            label.draw(at: CGPoint(x: 24, y: 24), withAttributes: [
                .font: UIFont.systemFont(ofSize: 40, weight: .semibold),
                .foregroundColor: UIColor.black.withAlphaComponent(0.6),
            ])
        }
    }

    @MainActor
    public func frame() throws -> CapturedFrame {
        guard let cg = render().cgImage else { throw PhotoFrameEncoder.EncodeError.encode }
        return PhotoFrameEncoder.frame(try PhotoFrameEncoder.encode(cgImage: cg))
    }
}
