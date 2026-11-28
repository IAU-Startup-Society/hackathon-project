import Domain
import Foundation

/// Generated tour contract types (`tours.ts`) → Domain models. Generated types never leave APIClient.
extension Mapping {
    static func tourList(_ dto: Components.Schemas.TourList) -> [TourSummary] {
        dto.items.map(tourSummary)
    }

    static func tourSummary(_ dto: Components.Schemas.TourSummary) -> TourSummary {
        TourSummary(
            id: uuid(dto.id),
            placeID: uuid(dto.placeId),
            kind: .make(rawValue: dto.kind.rawValue),
            title: localized(dto.title),
            status: .make(rawValue: dto.status.rawValue),
            version: dto.version,
            stopCount: dto.stopCount,
            publishedAt: dto.publishedAt,
            isFixture: dto.isFixture
        )
    }

    static func tourDetail(_ dto: Components.Schemas.TourDetail, baseURL: URL) -> TourDetail {
        TourDetail(
            id: uuid(dto.id),
            placeID: uuid(dto.placeId),
            placeName: dto.placeName,
            kind: .make(rawValue: dto.kind.rawValue),
            title: localized(dto.title),
            status: .make(rawValue: dto.status.rawValue),
            version: dto.version,
            startNodeID: dto.startNodeId.flatMap(UUID.init(uuidString:)),
            capturePermission: dto.capturePermission,
            publishedAt: dto.publishedAt,
            isFixture: dto.isFixture,
            nodes: dto.nodes.map { tourNode($0, baseURL: baseURL) }.sorted { $0.sortIndex < $1.sortIndex }
        )
    }

    static func tourNode(_ dto: Components.Schemas.TourNode, baseURL: URL) -> TourNode {
        TourNode(
            id: uuid(dto.id),
            sortIndex: dto.sortIndex,
            caption: localized(dto.caption),
            checkpoint: dto.checkpoint.map { TourCheckpointRef(id: uuid($0.id), type: .make(rawValue: $0._type.rawValue), name: $0.name) },
            floorLabel: dto.floorLabel,
            projection: .make(rawValue: dto.projection.rawValue),
            initialYawDeg: dto.initialYawDeg,
            initialPitchDeg: dto.initialPitchDeg,
            northOffsetDeg: dto.northOffsetDeg,
            image: tourImage(dto.media, baseURL: baseURL),
            hotspots: dto.hotspots.map(hotspot),
            links: dto.links.map(tourLink),
            summary: TourNodeSummary(
                stopNumber: dto.summary.stopNumber,
                stopCount: dto.summary.stopCount,
                observationHotspotCount: dto.summary.observationHotspotCount,
                infoHotspotCount: dto.summary.infoHotspotCount,
                exitCount: dto.summary.exitCount
            )
        )
    }

    static func tourImage(_ dto: Components.Schemas.TourMedia, baseURL: URL) -> TourImageSource {
        // The contract only guarantees a non-empty string; an unusable URL fails at load time and shows Retry.
        let url = mediaURL(dto.url, baseURL: baseURL) ?? URL(string: "about:blank")!
        return .remote(url: url, width: dto.width, height: dto.height, expiresAt: dto.expiresAt)
    }

    /// Resolves a media URL from a tour response. The API sends path-absolute, pre-signed URLs relative to the API
    /// base URL (e.g. `/v1/media/<id>/content?v=display&exp=…&sig=…`); absolute URLs are used as they are.
    /// When the base URL itself has a path, it is prefixed once — never doubled (`…/v1` + `/v1/media/…`).
    static func mediaURL(_ raw: String, baseURL: URL) -> URL? {
        if let absolute = URL(string: raw), absolute.scheme != nil { return absolute }
        guard raw.hasPrefix("/"), var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false),
              let relative = URLComponents(string: raw)
        else { return nil }
        var basePath = components.percentEncodedPath
        while basePath.hasSuffix("/") { basePath.removeLast() }
        let path = relative.percentEncodedPath
        components.percentEncodedPath = basePath.isEmpty || path == basePath || path.hasPrefix(basePath + "/")
            ? path
            : basePath + path
        components.percentEncodedQuery = relative.percentEncodedQuery
        components.fragment = nil
        return components.url
    }

    static func tourLink(_ dto: Components.Schemas.TourLink) -> TourLink {
        TourLink(
            id: uuid(dto.id),
            toNodeID: uuid(dto.toNodeId),
            label: localized(dto.label),
            anchor: tourAnchor(dto.anchor),
            checkpointConnectionID: dto.checkpointConnectionId.flatMap(UUID.init(uuidString:)),
            connectionMode: dto.connectionMode?.rawValue
        )
    }

    static func hotspot(_ dto: Components.Schemas.Hotspot) -> Hotspot {
        Hotspot(
            id: uuid(dto.id),
            kind: .make(rawValue: dto.kind.rawValue),
            anchor: tourAnchor(dto.anchor),
            label: dto.label.map { LocalizedText(en: $0.en, tr: $0.tr) },
            observation: dto.observation.map { obs in
                HotspotObservation(
                    id: uuid(obs.id),
                    feature: .make(rawValue: obs.featureType.rawValue),
                    attributes: featureAttributes(obs.attributes),
                    checkpointID: obs.checkpointId.flatMap(UUID.init(uuidString:)),
                    verificationLevel: .make(rawValue: obs.verificationLevel.rawValue),
                    publicationState: obs.publicationState.rawValue,
                    observedAt: obs.observedAt,
                    publishedAt: obs.publishedAt,
                    isFixture: obs.isFixture
                )
            }
        )
    }

    static func featureAttributes(_ dto: Components.Schemas.ObservationAttributes) -> HotspotObservation.Attributes {
        HotspotObservation.Attributes(
            visibleStepCount: dto.visibleStepCount,
            allStepsVisible: dto.allStepsVisible,
            handrailLeft: dto.handrailLeft?.rawValue,
            handrailRight: dto.handrailRight?.rawValue,
            sides: dto.sides?.rawValue,
            doorOperation: dto.doorOperation?.rawValue,
            condition: dto.condition?.rawValue,
            obstructionKind: dto.kind?.rawValue,
            blocksPassage: dto.blocksPassage?.rawValue,
            stepFreeRoute: dto.stepFreeRoute?.rawValue,
            via: dto.via?.rawValue,
            status: dto.status?.rawValue,
            designated: dto.designated?.rawValue,
            clear: dto.clear?.rawValue,
            levelCount: dto.levelCount,
            accessibleRestroomAbsent: dto.accessibleRestroomAbsent,
            seatingAbsent: dto.seatingAbsent
        )
    }

    static func tourAnchor(_ dto: Components.Schemas.TourAnchor) -> TourAnchor {
        switch dto {
        case .image(let anchor): .image(x: anchor.x, y: anchor.y)
        case .spherical(let anchor): .spherical(yawDeg: anchor.yawDeg, pitchDeg: anchor.pitchDeg)
        }
    }

    static func localized(_ dto: Components.Schemas.LocalizedText) -> LocalizedText {
        LocalizedText(en: dto.en, tr: dto.tr)
    }
}
