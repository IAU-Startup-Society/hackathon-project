import CoreImage
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Rotates a sensor-orientation pixel buffer upright, scales each axis to an exact target size and encodes JPEG
/// **without any metadata** (no EXIF, no GPS, no TIFF/maker dictionaries) — 09 §3.2 step 3, 10 §6.
///
/// Not thread-safe by itself (`CIContext` is, but keep one encoder per actor); `KeyframeCapture` owns one.
final class UprightJPEGEncoder {
    enum EncodeError: Error { case render, encode }

    private let context: CIContext
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    init() {
        context = CIContext(options: [.cacheIntermediates: false, .name: "SpatialKit.keyframe"])
    }

    /// The upright, scaled image as a CGImage.
    func uprightImage(_ buffer: CVPixelBuffer, orientation: FrameOrientation, size: PixelSize) throws -> CGImage {
        let oriented = CIImage(cvPixelBuffer: buffer).oriented(orientation.cgImagePropertyOrientation)
        let extent = oriented.extent
        let sx = CGFloat(size.width) / extent.width, sy = CGFloat(size.height) / extent.height
        let scaled = oriented
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy), highQualityDownsample: true)
        let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        guard let cg = context.createCGImage(scaled, from: rect, format: .RGBA8, colorSpace: colorSpace) else {
            throw EncodeError.render
        }
        return cg
    }

    /// JPEG data with only the compression quality as a destination option: ImageIO then writes no metadata.
    static func jpegData(_ image: CGImage, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw EncodeError.encode
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw EncodeError.encode }
        guard let stripped = stripMetadata(data as Data) else { throw EncodeError.encode }
        return stripped
    }

    /// Removes metadata segments ImageIO adds even without properties: APP1 (a minimal Exif with pixel dimensions
    /// and colour space; also where XMP lives), APP13 (Photoshop/IPTC) and COM. Keeps APP0 (JFIF), APP2 (ICC
    /// profile) and every image segment. Returns `nil` for data that is not a well-formed JPEG header.
    static func stripMetadata(_ jpeg: Data) -> Data? {
        let bytes = [UInt8](jpeg)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var out = Data([0xFF, 0xD8])
        out.reserveCapacity(bytes.count)
        var i = 2
        while i + 4 <= bytes.count {
            guard bytes[i] == 0xFF else { return nil }
            let marker = bytes[i + 1]
            if marker == 0xDA {   // start of scan: the rest is entropy-coded data + EOI
                out.append(contentsOf: bytes[i...])
                return out
            }
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            guard length >= 2, i + 2 + length <= bytes.count else { return nil }
            let drop = marker == 0xE1 || marker == 0xED || marker == 0xFE
            if !drop { out.append(contentsOf: bytes[i..<(i + 2 + length)]) }
            i += 2 + length
        }
        return nil
    }
}

extension FrameOrientation {
    var cgImagePropertyOrientation: CGImagePropertyOrientation {
        switch self {
        case .up: .up
        case .right: .right
        case .down: .down
        case .left: .left
        }
    }
}
