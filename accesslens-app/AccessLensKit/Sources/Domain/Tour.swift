import Foundation

// AccessView tours (06 §4.8, 07 §4.9, 09 §6) — app-side models of contract `tours.ts`.
// One node-graph model for every tour type: tours → nodes → links + hotspots → observations.
// A tour link only says "the photographer went from here to there"; it is never traversability
// evidence (09 §6.4), so nothing here carries a suitability or "accessible" flag for a link.

/// Author-written text in both app languages (ADR-017). Clients show the device language.
public struct LocalizedText: Codable, Hashable, Sendable {
    public var en: String
    public var tr: String

    public init(en: String, tr: String) {
        self.en = en
        self.tr = tr
    }

    /// Turkish when the locale's language is Turkish, English otherwise (English is the development language).
    public func resolved(for locale: Locale = .current) -> String {
        locale.language.languageCode?.identifier == "tr" ? tr : en
    }
}

/// `TourKind`. Clients always show the matching label ("Photo walkthrough" / "360° tour").
public enum TourKind: OpenEnum {
    case photoWalkthrough, panorama360, mesh3D
    case unknown(String)

    private static let known: [(TourKind, String)] = [
        (.photoWalkthrough, "photo_walkthrough"), (.panorama360, "panorama_360"), (.mesh3D, "mesh_3d"),
    ]

    public static func make(rawValue: String) -> TourKind {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public enum TourStatus: OpenEnum {
    case draft, published, archived
    case unknown(String)

    private static let known: [(TourStatus, String)] = [(.draft, "draft"), (.published, "published"), (.archived, "archived")]

    public static func make(rawValue: String) -> TourStatus {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

/// `TourNodeProjection`: flat photos use image anchors, panoramas yaw/pitch anchors.
public enum TourNodeProjection: OpenEnum {
    case flat, equirectangular, cylindricalPartial
    case unknown(String)

    private static let known: [(TourNodeProjection, String)] = [
        (.flat, "flat"), (.equirectangular, "equirectangular"), (.cylindricalPartial, "cylindrical_partial"),
    ]

    public static func make(rawValue: String) -> TourNodeProjection {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}

public enum HotspotKind: OpenEnum {
    case observation, info
    case unknown(String)

    public static func make(rawValue: String) -> HotspotKind {
        switch rawValue {
        case "observation": .observation
        case "info": .info
        default: .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .observation: "observation"
        case .info: "info"
        case .unknown(let raw): raw
        }
    }
}

/// `tour_links.anchor` / `hotspots.anchor`.
public enum TourAnchor: Hashable, Sendable {
    /// Position on a flat photo: x right, y down, both 0…1 of the upright image (09 §6.2).
    case image(x: Double, y: Double)
    /// Direction inside a panorama in degrees; yaw 0 = image centre, positive to the right.
    case spherical(yawDeg: Double, pitchDeg: Double)
}

/// Where a node's picture comes from.
public enum TourImageSource: Hashable, Sendable {
    /// Short-lived signed URL plus the pixel size of the upright display version.
    case remote(url: URL, width: Int, height: Int, expiresAt: Date?)
    /// A neutral drawing made on the device for fixture tours (never a photo). `index` picks the scene.
    case sample(index: Int)
    /// A 2:1 equirectangular TEST PATTERN drawn on the device for fixture 360° nodes (grid, yaw/pitch lines, burned-in
    /// "TEST PATTERN" labels) — never a photo and never a realistic panorama. `index` picks the variant.
    case samplePanorama(index: Int)

    /// Pixel size used to fit the image and place anchors. Sample scenes alternate landscape and portrait.
    public var pixelSize: (width: Int, height: Int) {
        switch self {
        case .remote(_, let width, let height, _): (width, height)
        case .sample(let index): index % 3 == 2 ? (1200, 1600) : (1600, 1200)
        case .samplePanorama: (4096, 2048)
        }
    }

    /// True for every image drawn on the device (fixture data), flat or panorama.
    public var isSample: Bool {
        switch self {
        case .sample, .samplePanorama: true
        case .remote: false
        }
    }
}

/// The published observation a hotspot opens (feature, attributes, tier, date — 07 §4.9).
public struct HotspotObservation: Hashable, Sendable, Identifiable {
    /// `FeatureType` registry (07 §5). Nested so it cannot clash with other phases' observation models.
    public enum Feature: OpenEnum {
        case entrance, stairs, step, threshold, ramp, curbRamp, raisedCurb, door, handrail, elevator, platformLift
        case escalator, passage, passageNarrowing, surface, obstruction, seating, accessibleRestroom
        case accessibleParking, routeCheck, placeSurvey
        case unknown(String)

        private static let known: [(Feature, String)] = [
            (.entrance, "entrance"), (.stairs, "stairs"), (.step, "step"), (.threshold, "threshold"), (.ramp, "ramp"),
            (.curbRamp, "curb_ramp"), (.raisedCurb, "raised_curb"), (.door, "door"), (.handrail, "handrail"),
            (.elevator, "elevator"), (.platformLift, "platform_lift"), (.escalator, "escalator"), (.passage, "passage"),
            (.passageNarrowing, "passage_narrowing"), (.surface, "surface"), (.obstruction, "obstruction"),
            (.seating, "seating"), (.accessibleRestroom, "accessible_restroom"),
            (.accessibleParking, "accessible_parking"), (.routeCheck, "route_check"), (.placeSurvey, "place_survey"),
        ]

        public static func make(rawValue: String) -> Feature {
            known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
        }

        public var rawValue: String {
            if case .unknown(let raw) = self { return raw }
            return Self.known.first { $0.0 == self }!.1
        }
    }

    /// Verification tier (06 §4.6).
    public enum VerificationLevel: OpenEnum {
        case none, contributorConfirmed, communityCorroborated, professionallyVerified
        case unknown(String)

        private static let known: [(VerificationLevel, String)] = [
            (.none, "none"), (.contributorConfirmed, "contributor_confirmed"),
            (.communityCorroborated, "community_corroborated"), (.professionallyVerified, "professionally_verified"),
        ]

        public static func make(rawValue: String) -> VerificationLevel {
            known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
        }

        public var rawValue: String {
            if case .unknown(let raw) = self { return raw }
            return Self.known.first { $0.0 == self }!.1
        }
    }

    /// Observation attributes (07 §5.2): the `FeatureAttributes` keys plus the human-only keys of
    /// `ObservationAttributes` (step-free route, lift status, designation, place survey). Enum-valued attributes keep
    /// the API's raw code so unknown values never fail.
    public struct Attributes: Hashable, Sendable {
        public var visibleStepCount: Int?
        public var allStepsVisible: Bool?
        public var handrailLeft: String?
        public var handrailRight: String?
        public var sides: String?
        public var doorOperation: String?
        public var condition: String?
        public var obstructionKind: String?
        public var blocksPassage: String?
        /// Entrance: `yes` / `no` — a person's answer to the step-free question (human only).
        public var stepFreeRoute: String?
        /// Entrance: `level` / `ramp` / `platform_lift` / `elevator` (human only).
        public var via: String?
        /// Elevator / platform lift: `operational` / `out_of_service` (human only).
        public var status: String?
        /// Accessible restroom designation confirmed by a person: `yes`.
        public var designated: String?
        /// Route check: `yes` = a person checked the route clear.
        public var clear: String?
        public var levelCount: Int?
        public var accessibleRestroomAbsent: Bool?
        public var seatingAbsent: Bool?

        public init(
            visibleStepCount: Int? = nil, allStepsVisible: Bool? = nil, handrailLeft: String? = nil,
            handrailRight: String? = nil, sides: String? = nil, doorOperation: String? = nil,
            condition: String? = nil, obstructionKind: String? = nil, blocksPassage: String? = nil,
            stepFreeRoute: String? = nil, via: String? = nil, status: String? = nil, designated: String? = nil,
            clear: String? = nil, levelCount: Int? = nil, accessibleRestroomAbsent: Bool? = nil, seatingAbsent: Bool? = nil
        ) {
            self.visibleStepCount = visibleStepCount
            self.allStepsVisible = allStepsVisible
            self.handrailLeft = handrailLeft
            self.handrailRight = handrailRight
            self.sides = sides
            self.doorOperation = doorOperation
            self.condition = condition
            self.obstructionKind = obstructionKind
            self.blocksPassage = blocksPassage
            self.stepFreeRoute = stepFreeRoute
            self.via = via
            self.status = status
            self.designated = designated
            self.clear = clear
            self.levelCount = levelCount
            self.accessibleRestroomAbsent = accessibleRestroomAbsent
            self.seatingAbsent = seatingAbsent
        }

        public static let empty = Attributes()
    }

    public var id: UUID
    public var feature: Feature
    public var attributes: Attributes
    public var checkpointID: UUID?
    public var verificationLevel: VerificationLevel
    /// `private` / `published` / `hidden`, raw.
    public var publicationState: String
    public var observedAt: Date
    public var publishedAt: Date?
    public var isFixture: Bool

    public init(
        id: UUID, feature: Feature, attributes: Attributes = .empty, checkpointID: UUID? = nil,
        verificationLevel: VerificationLevel, publicationState: String = "published",
        observedAt: Date, publishedAt: Date? = nil, isFixture: Bool
    ) {
        self.id = id
        self.feature = feature
        self.attributes = attributes
        self.checkpointID = checkpointID
        self.verificationLevel = verificationLevel
        self.publicationState = publicationState
        self.observedAt = observedAt
        self.publishedAt = publishedAt
        self.isFixture = isFixture
    }
}

public struct Hotspot: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var kind: HotspotKind
    public var anchor: TourAnchor
    /// Author label shown instead of the feature name; `nil` = use the localized feature name.
    public var label: LocalizedText?
    /// Present for `kind == .observation`.
    public var observation: HotspotObservation?

    public init(id: UUID, kind: HotspotKind, anchor: TourAnchor, label: LocalizedText? = nil, observation: HotspotObservation? = nil) {
        self.id = id
        self.kind = kind
        self.anchor = anchor
        self.label = label
        self.observation = observation
    }
}

/// An exit from a stop. Says only where the next photo was taken — never whether the way is usable (09 §6.4).
public struct TourLink: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var toNodeID: UUID
    /// Button text, e.g. "To the corridor".
    public var label: LocalizedText
    public var anchor: TourAnchor
    public var checkpointConnectionID: UUID?
    /// Raw `connection_mode` of the referenced connection, if any. Not evidence of usability.
    public var connectionMode: String?

    public init(id: UUID, toNodeID: UUID, label: LocalizedText, anchor: TourAnchor, checkpointConnectionID: UUID? = nil, connectionMode: String? = nil) {
        self.id = id
        self.toNodeID = toNodeID
        self.label = label
        self.anchor = anchor
        self.checkpointConnectionID = checkpointConnectionID
        self.connectionMode = connectionMode
    }
}

/// Deterministic per-node counts for the text tour and VoiceOver (07 §4.9).
public struct TourNodeSummary: Hashable, Sendable {
    public var stopNumber: Int
    public var stopCount: Int
    public var observationHotspotCount: Int
    public var infoHotspotCount: Int
    public var exitCount: Int

    public init(stopNumber: Int, stopCount: Int, observationHotspotCount: Int, infoHotspotCount: Int, exitCount: Int) {
        self.stopNumber = stopNumber
        self.stopCount = stopCount
        self.observationHotspotCount = observationHotspotCount
        self.infoHotspotCount = infoHotspotCount
        self.exitCount = exitCount
    }
}

public struct TourCheckpointRef: Hashable, Sendable {
    public var id: UUID
    public var type: CheckpointType
    public var name: String

    public init(id: UUID, type: CheckpointType, name: String) {
        self.id = id
        self.type = type
        self.name = name
    }
}

public struct TourNode: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var sortIndex: Int
    /// Also the heading of the stop in the text tour.
    public var caption: LocalizedText
    public var checkpoint: TourCheckpointRef?
    public var floorLabel: String?
    public var projection: TourNodeProjection
    public var initialYawDeg: Double
    public var initialPitchDeg: Double
    /// `northOffsetDeg`: yaw of true north in this panorama, if known (06 §4.8). Lets the viewer keep the compass heading
    /// between panoramas. Nil for flat photos and when not recorded.
    public var northOffsetDeg: Double?
    /// When the picture was taken, if known (not in contract v0 yet, so nil for API tours). Shown as "captured <date>".
    public var capturedAt: Date?
    public var image: TourImageSource
    /// In reading order (server order).
    public var hotspots: [Hotspot]
    /// Exits, ordered by the target stop.
    public var links: [TourLink]
    public var summary: TourNodeSummary

    public init(
        id: UUID, sortIndex: Int, caption: LocalizedText, checkpoint: TourCheckpointRef? = nil, floorLabel: String? = nil,
        projection: TourNodeProjection = .flat, initialYawDeg: Double = 0, initialPitchDeg: Double = 0,
        northOffsetDeg: Double? = nil, capturedAt: Date? = nil,
        image: TourImageSource, hotspots: [Hotspot], links: [TourLink], summary: TourNodeSummary
    ) {
        self.id = id
        self.sortIndex = sortIndex
        self.caption = caption
        self.checkpoint = checkpoint
        self.floorLabel = floorLabel
        self.projection = projection
        self.initialYawDeg = initialYawDeg
        self.initialPitchDeg = initialPitchDeg
        self.northOffsetDeg = northOffsetDeg
        self.capturedAt = capturedAt
        self.image = image
        self.hotspots = hotspots
        self.links = links
        self.summary = summary
    }
}

/// `GET /v1/places/{placeId}/tours` item.
public struct TourSummary: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var placeID: UUID
    public var kind: TourKind
    public var title: LocalizedText
    public var status: TourStatus
    public var version: Int
    public var stopCount: Int
    public var publishedAt: Date?
    /// Fixture tours (demo data) must be labelled "Demo fixture".
    public var isFixture: Bool

    public init(
        id: UUID, placeID: UUID, kind: TourKind, title: LocalizedText, status: TourStatus, version: Int,
        stopCount: Int, publishedAt: Date?, isFixture: Bool
    ) {
        self.id = id
        self.placeID = placeID
        self.kind = kind
        self.title = title
        self.status = status
        self.version = version
        self.stopCount = stopCount
        self.publishedAt = publishedAt
        self.isFixture = isFixture
    }
}

/// `GET /v1/tours/{tourId}`.
public struct TourDetail: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var placeID: UUID
    public var placeName: String
    public var kind: TourKind
    public var title: LocalizedText
    public var status: TourStatus
    public var version: Int
    public var startNodeID: UUID?
    /// Who allowed the capture, how and when.
    public var capturePermission: String
    public var publishedAt: Date?
    public var isFixture: Bool
    /// Ordered by `sortIndex`.
    public var nodes: [TourNode]

    public init(
        id: UUID, placeID: UUID, placeName: String, kind: TourKind, title: LocalizedText, status: TourStatus,
        version: Int, startNodeID: UUID?, capturePermission: String, publishedAt: Date?, isFixture: Bool, nodes: [TourNode]
    ) {
        self.id = id
        self.placeID = placeID
        self.placeName = placeName
        self.kind = kind
        self.title = title
        self.status = status
        self.version = version
        self.startNodeID = startNodeID
        self.capturePermission = capturePermission
        self.publishedAt = publishedAt
        self.isFixture = isFixture
        self.nodes = nodes
    }

    public func node(id: UUID) -> TourNode? {
        nodes.first { $0.id == id }
    }

    /// The start node, falling back to the first node by sort order.
    public var startNode: TourNode? {
        startNodeID.flatMap(node(id:)) ?? nodes.first
    }
}
