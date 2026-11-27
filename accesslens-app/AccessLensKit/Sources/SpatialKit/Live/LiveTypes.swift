import Foundation
import simd

// Live 2.0 core types (docs/live-2/02-architecture.md §3). Coordinate spaces are explicit:
//
// - **Upright-normalised** (`UprightPoint`, `UprightRect`): 0…1 of the upright camera image (what a person sees
//   in portrait), origin top-left, y down. Region hints, model masks and cloud boxes all live here.
// - **Map pixels**: integer cells of a segmentation map (`SegmentationMap.width × height`) covering the upright
//   image with no letterbox (the model input is a scale-fill of the upright frame).
// - **Sensor pixels**: `ARFrame.capturedImage` (landscape), the space of the intrinsics.
// - **View points**: the ARView's coordinate space (aspect-fill crop of the sensor image via `displayTransform`).
// - **World**: ARKit world metres (y up).
//
// Conversions are in `OverlayProjection` (upright → view, with rotation compensation) and `ImageTransform`.

/// Point in upright-normalised image space (top-left origin).
public typealias UprightPoint = SIMD2<Double>

/// Axis-aligned rectangle in upright-normalised space.
public struct UprightRect: Sendable, Hashable, Codable {
    public var x0: Double, y0: Double, x1: Double, y1: Double

    public init(x0: Double, y0: Double, x1: Double, y1: Double) {
        self.x0 = min(x0, x1); self.y0 = min(y0, y1)
        self.x1 = max(x0, x1); self.y1 = max(y0, y1)
    }

    /// From `[x0, y0, x1, y1]`; nil when malformed.
    public init?(_ a: [Double]) {
        guard a.count == 4, a.allSatisfy({ $0.isFinite }), a[0] < a[2], a[1] < a[3] else { return nil }
        self.init(x0: a[0], y0: a[1], x1: a[2], y1: a[3])
    }

    public var width: Double { x1 - x0 }
    public var height: Double { y1 - y0 }
    public var area: Double { max(0, width) * max(0, height) }
    public var center: UprightPoint { UprightPoint((x0 + x1) / 2, (y0 + y1) / 2) }
    public var array: [Double] { [x0, y0, x1, y1] }

    public func iou(_ o: UprightRect) -> Double {
        let ix = max(0, min(x1, o.x1) - max(x0, o.x0)), iy = max(0, min(y1, o.y1) - max(y0, o.y0))
        let inter = ix * iy
        let union = area + o.area - inter
        return union > 0 ? inter / union : 0
    }

    /// Fraction of `self` covered by `o`.
    public func coverage(by o: UprightRect) -> Double {
        let ix = max(0, min(x1, o.x1) - max(x0, o.x0)), iy = max(0, min(y1, o.y1) - max(y0, o.y0))
        return area > 0 ? ix * iy / area : 0
    }
}

/// Everything about one camera frame the live pipeline needs, copied on the main thread (the `ARFrame` is never
/// retained). Immutable; identified by `id`.
public struct LiveFrameContext: Sendable, Equatable {
    public let id: UUID
    /// ARKit session this frame belongs to (results from an earlier session are discarded).
    public let sessionID: UUID
    /// `ARFrame.timestamp` (system uptime seconds).
    public let timestamp: TimeInterval
    public let orientation: FrameOrientation
    public let sensorSize: PixelSize
    public let intrinsics: CameraIntrinsics
    /// Camera → world at capture.
    public let cameraTransform: simd_float4x4
    public let trackingState: TrackingStateCode
    public let hasSceneDepth: Bool

    public init(
        id: UUID = UUID(), sessionID: UUID, timestamp: TimeInterval, orientation: FrameOrientation, sensorSize: PixelSize,
        intrinsics: CameraIntrinsics, cameraTransform: simd_float4x4, trackingState: TrackingStateCode, hasSceneDepth: Bool
    ) {
        self.id = id
        self.sessionID = sessionID
        self.timestamp = timestamp
        self.orientation = orientation
        self.sensorSize = sensorSize
        self.intrinsics = intrinsics
        self.cameraTransform = cameraTransform
        self.trackingState = trackingState
        self.hasSceneDepth = hasSceneDepth
    }

    public var imageTransform: ImageTransform {
        ImageTransform(orientation: orientation, sensorSize: sensorSize, uploadSize: orientation.swapsAxes ? sensorSize.transposed : sensorSize)
    }
}

/// What a segmented region is, for the accessibility logic. Independent of the model's label names.
public enum LiveObjectClass: String, Sendable, Hashable, CaseIterable, Codable {
    // Movable / temporary
    case chair, table, sofa, bench, bag, luggage, box, cart, bin, bicycle, plantPot, person
    // Structural
    case stairs, door, column
    /// A physical object whose category the model does not know or does not map (still potentially a barrier).
    case unknownObject

    public var isStructural: Bool { self == .stairs || self == .door || self == .column }
    public var isPerson: Bool { self == .person }
    /// A level change (stairs) matters for step-free needs.
    public var isLevelChange: Bool { self == .stairs }
}

/// Role of a segmentation label in the scene.
public enum SegmentationRole: Sendable, Hashable {
    /// Walkable ground (floor, rug, pavement, road…).
    case walkable
    /// Background that is not an obstacle candidate (wall, ceiling, sky, window, light…).
    case background
    /// A physical object or feature that may matter for movement.
    case object(LiveObjectClass)
}

/// Maps model labels (COCO-panoptic names as shipped in the DETR model's metadata) to roles. Unknown labels that
/// are not explicitly background become `.object(.unknownObject)` so unfamiliar obstructions are not discarded.
public struct SegmentationLabelMap: Sendable {
    public let labels: [String]
    public let roles: [SegmentationRole]

    public init(labels: [String]) {
        self.labels = labels
        roles = labels.map(Self.role(for:))
    }

    public func role(of classIndex: Int) -> SegmentationRole {
        classIndex >= 0 && classIndex < roles.count ? roles[classIndex] : .background
    }

    public func label(of classIndex: Int) -> String {
        classIndex >= 0 && classIndex < labels.count ? labels[classIndex] : "unknown"
    }

    static let walkable: Set<String> = [
        "floor (wood)", "floor (other)", "floor-wood", "floor-other-merged", "rug", "rug-merged", "pavement",
        "pavement-merged", "road", "gravel", "dirt", "dirt-merged", "sand", "grass", "grass-merged", "playingfield",
        "platform", "railroad", "snow",
    ]

    /// Labels that are never obstacle candidates in an indoor/outdoor walk scene. (`--` = unused class slot.)
    static let background: Set<String> = [
        "--", "", "wall (brick)", "wall (stone)", "wall (tile)", "wall (wood)", "wall (other)", "wall-other-merged",
        "ceiling", "ceiling-merged", "sky (other)", "sky-other-merged", "window (blind)", "window (other)",
        "window-other", "light", "mirror", "curtain", "banner", "building (other)", "building-other-merged", "house",
        "roof", "tree", "tree-merged", "mountain", "mountain-merged", "sea", "river", "water (other)", "water-other",
        "bridge", "net", "tent", "fence", "fence-merged", "flower", "food (other)", "fruit", "paper", "paper-merged",
        "towel", "blanket", "pillow", "tv", "laptop", "keyboard", "mouse", "remote", "cell phone", "clock",
        "vase", "scissors", "hair drier", "toothbrush", "fork", "knife", "spoon", "bowl", "banana",
        "apple", "sandwich", "orange", "broccoli", "carrot", "hot dog", "pizza", "donut", "cake", "wine glass", 
        "airplane", "train", "boat", "bird", "tie", "shelf", "cabinet",
        "cabinet-merged", "counter", "refrigerator", "oven", "microwave", "toaster", "sink", "rock", "rock-merged",
        "traffic light", "stop sign", "parking meter",
    ]

    static let objects: [String: LiveObjectClass] = [
        "chair": .chair, "couch": .sofa, "bench": .bench, "dining table": .table, "table": .table,
        "table-merged": .table, "bed": .sofa, "toilet": .unknownObject, "backpack": .bag, "handbag": .bag,
        "suitcase": .luggage, "cardboard": .box, "bicycle": .bicycle, "motorcycle": .bicycle, "potted plant": .plantPot,
        "fire hydrant": .column, "person": .person, "stairs": .stairs, "door": .door, "door-stuff": .door,
        "skateboard": .unknownObject, "skis": .unknownObject, "snowboard": .unknownObject,
        "baseball bat": .unknownObject, "tennis racket": .unknownObject, "surfboard": .unknownObject,
        "car": .unknownObject, "truck": .unknownObject, "bus": .unknownObject, "dog": .unknownObject,
        "cat": .unknownObject,
        // Small portable things the model knows: an obstacle only when standing on the floor (unknown-object rules).
        "bottle": .unknownObject, "cup": .unknownObject, "book": .unknownObject, "umbrella": .unknownObject,
        "sports ball": .unknownObject, "teddy bear": .unknownObject, "frisbee": .unknownObject, "kite": .unknownObject,
    ]

    static func role(for label: String) -> SegmentationRole {
        let l = label.lowercased()
        if walkable.contains(l) { return .walkable }
        if let cls = objects[l] { return .object(cls) }
        if background.contains(l) { return .background }
        return .object(.unknownObject)
    }
}
