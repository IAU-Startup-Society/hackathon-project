import CoreML
import CoreVideo
import Foundation
import ImageIO
import Vision

/// What the overlay and the docs need to know about the active on-device model.
public struct SegmentationModelDescriptor: Sendable, Equatable {
    public var name: String
    public var kind: Kind
    public var inputSize: PixelSize
    public var license: String
    public var classCount: Int

    public enum Kind: String, Sendable { case semantic, instance }
}

public enum SegmentationError: Error, Sendable, Equatable {
    case modelMissing
    case modelLoadFailed(String)
    case noOutput
    case unexpectedOutput(String)
}

/// Seam between the live pipeline and any on-device model (docs/live-2/02 §4). Implementations are called on the
/// engine's own serial queue, one frame at a time.
public protocol SegmentationModelAdapter: Sendable {
    var descriptor: SegmentationModelDescriptor { get }
    var labelMap: SegmentationLabelMap { get }
    /// Segments one camera frame. `orientation` makes the input upright (Vision rotates before scale-fill), so the
    /// returned map is in upright-normalised space with no letterbox.
    func segment(_ pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) throws -> SegmentationMap
}

/// Apple-converted DETR ResNet-50 semantic segmentation (COCO-panoptic labels incl. floor, stairs, chair…).
/// Upstream facebookresearch/detr, Apache-2.0; Core ML conversion by Apple (developer.apple.com/machine-learning/models).
/// Input 448×448 colour image; output `semanticPredictions` Int32 448×448 class indices; labels in the model's
/// `com.apple.coreml.model.preview.params` metadata. See docs/live-2/01 and scripts/fetch-live-models.sh.
public final class CoreMLSemanticSegmenter: SegmentationModelAdapter, @unchecked Sendable {
    // @unchecked: `VNCoreMLModel` is immutable after creation and only used from the engine's serial queue.
    public static let bundledModelName = "DETRResnet50SemanticSegmentationF16P8"

    public let descriptor: SegmentationModelDescriptor
    public let labelMap: SegmentationLabelMap
    private let model: VNCoreMLModel
    private let outputName: String

    /// Loads the compiled model (`.mlmodelc`). `computeUnits` defaults to `.all` (Neural Engine where Core ML chooses
    /// it); measure on the device — see docs/live-2/05.
    public init(modelURL: URL, computeUnits: MLComputeUnits = .all) throws {
        let config = MLModelConfiguration()
        config.computeUnits = computeUnits
        let ml: MLModel
        do { ml = try MLModel(contentsOf: modelURL, configuration: config) } catch {
            throw SegmentationError.modelLoadFailed(String(describing: error))
        }
        let desc = ml.modelDescription
        guard let out = desc.outputDescriptionsByName.first(where: { $0.value.type == .multiArray }) else {
            throw SegmentationError.unexpectedOutput("no multiarray output")
        }
        outputName = out.key
        let labels = Self.labels(from: desc)
        guard !labels.isEmpty else { throw SegmentationError.unexpectedOutput("no labels in metadata") }
        labelMap = SegmentationLabelMap(labels: labels)
        let input = desc.inputDescriptionsByName.values.first?.imageConstraint
        descriptor = SegmentationModelDescriptor(
            name: modelURL.deletingPathExtension().lastPathComponent, kind: .semantic,
            inputSize: PixelSize(width: input?.pixelsWide ?? 0, height: input?.pixelsHigh ?? 0),
            license: (desc.metadata[.license] as? String) ?? "unknown", classCount: labels.count
        )
        do { model = try VNCoreMLModel(for: ml) } catch {
            throw SegmentationError.modelLoadFailed(String(describing: error))
        }
    }

    /// The compiled model in the app bundle, or nil when it was not fetched before building (the Lens then shows
    /// "On-device detection not installed" — never a fake result).
    public static func bundledModelURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: bundledModelName, withExtension: "mlmodelc")
    }

    static func labels(from desc: MLModelDescription) -> [String] {
        let meta = desc.metadata[.creatorDefinedKey] as? [String: String] ?? [:]
        for value in meta.values where value.contains("\"labels\"") {
            if let data = value.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let labels = obj["labels"] as? [String] { return labels }
        }
        if let classes = desc.classLabels as? [String] { return classes }
        return []
    }

    public func segment(_ pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) throws -> SegmentationMap {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation, options: [:])
        try handler.perform([request])
        guard let obs = request.results?.first as? VNCoreMLFeatureValueObservation,
              let array = obs.featureValue.multiArrayValue else { throw SegmentationError.noOutput }
        return try Self.map(from: array)
    }

    /// Segments an already upright still image (photo mode).
    public func segment(cgImage: CGImage) throws -> SegmentationMap {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        try VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:]).perform([request])
        guard let obs = request.results?.first as? VNCoreMLFeatureValueObservation,
              let array = obs.featureValue.multiArrayValue else { throw SegmentationError.noOutput }
        return try Self.map(from: array)
    }

    /// Int32 (or Float) `[…, H, W]` multiarray → class map, honouring strides.
    static func map(from a: MLMultiArray) throws -> SegmentationMap {
        let shape = a.shape.map(\.intValue), strides = a.strides.map(\.intValue)
        guard shape.count >= 2 else { throw SegmentationError.unexpectedOutput("rank \(shape.count)") }
        let h = shape[shape.count - 2], w = shape[shape.count - 1]
        let sy = strides[strides.count - 2], sx = strides[strides.count - 1]
        var classes = [UInt16](repeating: 0, count: w * h)
        switch a.dataType {
        case .int32:
            let p = a.dataPointer.assumingMemoryBound(to: Int32.self)
            for y in 0..<h { for x in 0..<w { classes[y * w + x] = UInt16(clamping: p[y * sy + x * sx]) } }
        case .float32:
            let p = a.dataPointer.assumingMemoryBound(to: Float.self)
            for y in 0..<h { for x in 0..<w { classes[y * w + x] = UInt16(clamping: Int(p[y * sy + x * sx])) } }
        default:
            for y in 0..<h { for x in 0..<w { classes[y * w + x] = UInt16(clamping: a[[NSNumber(value: y), NSNumber(value: x)]].intValue) } }
        }
        return SegmentationMap(width: w, height: h, classes: classes)
    }
}

/// Result of one local inference pass.
public struct LocalInferenceResult: Sendable {
    public let frame: LiveFrameContext
    public let map: SegmentationMap
    public let instances: [SegmentedInstance]
    /// Model time only.
    public let inferenceMs: Double
    /// Model + instance extraction.
    public let totalMs: Double
}

/// Runs the adapter on a dedicated serial queue (never the main thread, never the Swift cooperative pool, which must
/// not be blocked by a 30–100 ms synchronous Core ML call).
public final class SegmentationEngine: @unchecked Sendable {
    // @unchecked: all mutable work happens on `queue`; `adapter`/`extractor` are immutable.
    public let adapter: any SegmentationModelAdapter
    private let extractor: InstanceExtractor
    private let queue = DispatchQueue(label: "accesslens.live.segmentation", qos: .userInitiated)

    public init(adapter: any SegmentationModelAdapter) {
        self.adapter = adapter
        extractor = InstanceExtractor(labelMap: adapter.labelMap)
    }

    public func run(_ buffer: CVPixelBuffer, frame: LiveFrameContext) async throws -> LocalInferenceResult {
        try await run(UncheckedBuffer(buffer: buffer), frame: frame)
    }

    func run(_ box: UncheckedBuffer, frame: LiveFrameContext) async throws -> LocalInferenceResult {
        try await withCheckedThrowingContinuation { cont in
            queue.async { [adapter, extractor] in
                let t0 = CFAbsoluteTimeGetCurrent()
                do {
                    let map = try adapter.segment(box.buffer, orientation: frame.orientation.cgImagePropertyOrientation)
                    let t1 = CFAbsoluteTimeGetCurrent()
                    let instances = extractor.extract(map)
                    let t2 = CFAbsoluteTimeGetCurrent()
                    cont.resume(returning: LocalInferenceResult(
                        frame: frame, map: map, instances: instances, inferenceMs: (t1 - t0) * 1000, totalMs: (t2 - t0) * 1000
                    ))
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }
}

extension SegmentationEngine {
    /// Photo mode: segments an upright still image (DETR adapter only) and extracts instances. Off the main thread.
    public func run(stillImage: CGImage) async throws -> (map: SegmentationMap, instances: [SegmentedInstance], ms: Double) {
        guard let detr = adapter as? CoreMLSemanticSegmenter else { throw SegmentationError.unexpectedOutput("still images need the DETR adapter") }
        let image = UncheckedImage(image: stillImage)
        let extractor = InstanceExtractor(labelMap: adapter.labelMap)
        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let t0 = CFAbsoluteTimeGetCurrent()
                do {
                    let map = try detr.segment(cgImage: image.image)
                    cont.resume(returning: (map, extractor.extract(map), (CFAbsoluteTimeGetCurrent() - t0) * 1000))
                } catch { cont.resume(throwing: error) }
            }
        }
    }
}

struct UncheckedImage: @unchecked Sendable { let image: CGImage }

/// A private deep copy of a pixel buffer that nothing mutates (see `PixelBufferCopy`).
struct UncheckedBuffer: @unchecked Sendable {
    let buffer: CVPixelBuffer
}
