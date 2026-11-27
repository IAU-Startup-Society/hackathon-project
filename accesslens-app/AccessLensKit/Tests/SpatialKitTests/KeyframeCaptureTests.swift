import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import simd
import Testing
@testable import SpatialKit

/// A full-range biplanar YCbCr buffer (the `ARFrame.capturedImage` format), black with one white block.
func makeSensorBuffer(size: PixelSize, block: CGRect) -> CVPixelBuffer {
    var out: CVPixelBuffer?
    let attrs: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any]()]
    CVPixelBufferCreate(kCFAllocatorDefault, size.width, size.height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs as CFDictionary, &out)
    let buffer = out!
    CVPixelBufferLockBaseAddress(buffer, [])
    let yBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt8.self)
    let yStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
    for row in 0..<size.height {
        for col in 0..<size.width {
            yBase[row * yStride + col] = block.contains(CGPoint(x: Double(col) + 0.5, y: Double(row) + 0.5)) ? 255 : 0
        }
    }
    let cBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 1)!.assumingMemoryBound(to: UInt8.self)
    let cStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
    for row in 0..<CVPixelBufferGetHeightOfPlane(buffer, 1) {
        for i in 0..<(CVPixelBufferGetWidthOfPlane(buffer, 1) * 2) { cBase[row * cStride + i] = 128 }
    }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    return buffer
}

/// Decodes a JPEG and returns its size and the centroid of bright pixels (normalised).
func brightCentroid(_ jpeg: Data) -> (size: PixelSize, centroid: ImagePoint)? {
    guard let src = CGImageSourceCreateWithData(jpeg as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = image.width, h = image.height
    var pixels = [UInt8](repeating: 0, count: w * h)
    let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var sx = 0.0, sy = 0.0, n = 0.0
    for row in 0..<h {
        for col in 0..<w where pixels[row * w + col] > 128 {
            sx += Double(col) + 0.5
            sy += Double(row) + 0.5
            n += 1
        }
    }
    guard n > 0 else { return nil }
    return (PixelSize(width: w, height: h), ImagePoint(sx / n / Double(w), sy / n / Double(h)))
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: TimeInterval
    init(_ value: TimeInterval) { self.value = value }
    var now: TimeInterval { lock.withLock { value } }
    func advance(_ dt: TimeInterval) { lock.withLock { value += dt } }
}

func snapshot(buffer: CVPixelBuffer, size: PixelSize, orientation: FrameOrientation, timestamp: TimeInterval = 100, depth: DepthSnapshot? = nil) -> FrameSnapshot {
    FrameSnapshot(
        image: buffer,
        cameraTransform: matrix_identity_float4x4,
        intrinsics: CameraIntrinsics(fx: 150, fy: 150, cx: Float(size.width) / 2, cy: Float(size.height) / 2),
        sensorSize: size,
        timestamp: timestamp,
        capturedAt: Date(timeIntervalSince1970: 1_800_000_000),
        trackingState: .normal,
        epoch: 2,
        orientation: orientation,
        depth: depth
    )
}

@Suite("Keyframe capture")
struct KeyframeCaptureTests {
    // Block in the sensor's upper-left area, deliberately asymmetric.
    let size = PixelSize(width: 240, height: 180)
    let block = CGRect(x: 30, y: 20, width: 40, height: 30)

    @Test("The encoder's rotation agrees with ImageTransform", arguments: FrameOrientation.allCases)
    func orientationAgreesWithGeometry(orientation: FrameOrientation) async throws {
        let capture = KeyframeCapture()
        let buffer = makeSensorBuffer(size: size, block: block)
        let result = try await capture.process(snapshot(buffer: buffer, size: size, orientation: orientation))
        let decoded = try #require(brightCentroid(result.jpeg))
        let t = result.context.geometry.imageTransform
        #expect(decoded.size == t.uploadSize)
        let expected = t.normalizedUpright(fromSensorPixel: ImagePoint(block.midX, block.midY))
        #expect(near(decoded.centroid, expected, 0.02), "\(orientation): got \(decoded.centroid), expected \(expected)")
    }

    @Test("Downscale to ≤ 1536 px and FrameMeta values")
    func downscaleAndMeta() async throws {
        let big = PixelSize(width: 1920, height: 1440)
        let bigBlock = CGRect(x: 1500, y: 1000, width: 200, height: 150)
        let capture = KeyframeCapture()
        let result = try await capture.process(snapshot(buffer: makeSensorBuffer(size: big, block: bigBlock), size: big, orientation: .right))
        let decoded = try #require(brightCentroid(result.jpeg))
        #expect(decoded.size == PixelSize(width: 1152, height: 1536))
        #expect(near(decoded.centroid, result.context.geometry.imageTransform.normalizedUpright(fromSensorPixel: ImagePoint(1600, 1075)), 0.01))
        let m = result.meta
        #expect(m.orientation == "right")
        #expect((m.imageWidth, m.imageHeight, m.sensorWidth, m.sensorHeight) == (1152, 1536, 1920, 1440))
        #expect(m.cameraIntrinsics == [150, 0, 960, 0, 150, 720, 0, 0, 1])
        #expect(m.trackingState == "normal")
        #expect(m.hasSceneDepth == false)
        #expect(m.clientFrameId == result.context.frameId)
        #expect(result.context.epoch == 2)
        #expect(near(result.context.scale, 0.8))
        // Thumbnail is small and upright.
        let thumb = try #require(brightCentroid(result.context.thumbnailJPEG))
        #expect(thumb.size == PixelSize(width: 240, height: 320))
    }

    @Test("The JPEG carries no EXIF, GPS or TIFF metadata")
    func noMetadata() async throws {
        let capture = KeyframeCapture()
        let result = try await capture.process(snapshot(buffer: makeSensorBuffer(size: size, block: block), size: size, orientation: .right))
        let src = try #require(CGImageSourceCreateWithData(result.jpeg as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyGPSDictionary] == nil)
        #expect(props[kCGImagePropertyTIFFDictionary] == nil)
        #expect(props[kCGImagePropertyExifDictionary] == nil)
        #expect(props[kCGImagePropertyIPTCDictionary] == nil)
        #expect(props[kCGImagePropertyExifAuxDictionary] == nil)
        // No APP1 "Exif\0\0" or XMP segment in the bytes.
        #expect(result.jpeg.range(of: Data("Exif".utf8)) == nil)
        #expect(result.jpeg.range(of: Data("http://ns.adobe.com/xap".utf8)) == nil)
        #expect(result.jpeg.prefix(2) == Data([0xFF, 0xD8]))
        #expect(result.jpeg.range(of: Data("Photoshop".utf8)) == nil)
        // Still a decodable image of the right size.
        #expect(brightCentroid(result.jpeg)?.size == PixelSize(width: 180, height: 240))
    }

    @Test("Metadata stripping rejects non-JPEG input")
    func stripRejectsGarbage() {
        #expect(UprightJPEGEncoder.stripMetadata(Data([0x89, 0x50, 0x4E, 0x47, 0, 0])) == nil)
        #expect(UprightJPEGEncoder.stripMetadata(Data([0xFF, 0xD8, 0xFF, 0xE1, 0xFF, 0xFF])) == nil)
    }

    @Test("Contexts expire 60 s after the frame and can be discarded")
    func lifetime() async throws {
        let clock = TestClock(100)
        let capture = KeyframeCapture(uptime: { clock.now })
        let buffer = makeSensorBuffer(size: size, block: block)
        let a = try await capture.process(snapshot(buffer: buffer, size: size, orientation: .right, timestamp: 100))
        clock.advance(30)
        let b = try await capture.process(snapshot(buffer: buffer, size: size, orientation: .right, timestamp: 130))
        #expect(await capture.context(for: a.context.frameId) != nil)
        clock.advance(31)   // a is 61 s old, b 31 s
        #expect(await capture.context(for: a.context.frameId) == nil)
        #expect(await capture.context(for: b.context.frameId) != nil)
        await capture.discard(b.context.frameId)
        #expect(await capture.storedFrameIds.isEmpty)
    }

    @Test("Tier A depth is kept on the context and flagged in FrameMeta")
    func depthKept() async throws {
        let depth = DepthSnapshot(size: PixelSize(width: 4, height: 3), depth: Array(repeating: 2, count: 12), confidence: Array(repeating: 2, count: 12))
        let result = try await KeyframeCapture().process(
            snapshot(buffer: makeSensorBuffer(size: size, block: block), size: size, orientation: .up, depth: depth)
        )
        #expect(result.meta.hasSceneDepth)
        #expect(result.context.depth == depth)
    }

    @Test("Pixel buffer deep copy duplicates every plane")
    func deepCopy() throws {
        let source = makeSensorBuffer(size: size, block: block)
        let copy = try #require(PixelBufferCopy.deepCopy(source))
        #expect(copy !== source)
        #expect(CVPixelBufferGetPixelFormatType(copy) == CVPixelBufferGetPixelFormatType(source))
        CVPixelBufferLockBaseAddress(copy, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(copy, .readOnly) }
        let y = CVPixelBufferGetBaseAddressOfPlane(copy, 0)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(copy, 0)
        #expect(y[25 * stride + 40] == 255)
        #expect(y[100 * stride + 200] == 0)
        let c = CVPixelBufferGetBaseAddressOfPlane(copy, 1)!.assumingMemoryBound(to: UInt8.self)
        #expect(c[0] == 128)
    }
}
