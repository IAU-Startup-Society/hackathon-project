import Domain
import Foundation

/// Generated Lens/capture contract types ↔ Domain models (07 §4.6–§4.7, §4.3, §4.5).
extension Mapping {
    struct InvalidRequestValue: Error, CustomStringConvertible {
        let field: String
        let value: String
        var description: String { "Value '\(value)' is not valid for \(field) in this contract version" }
    }

    // MARK: Analysis

    static func analysis(_ dto: Components.Schemas.KeyframeAnalysisResponse) -> AnalysisResult {
        let frameId = uuid(dto.frameId)
        return AnalysisResult(
            frameId: frameId,
            analysisId: uuid(dto.analysisId),
            status: .make(rawValue: dto.status.rawValue),
            provider: .make(rawValue: dto.provider.rawValue),
            model: dto.model,
            promptVersion: dto.promptVersion,
            isFixture: dto.isFixture,
            latencyMs: dto.latencyMs,
            sceneType: dto.sceneType.rawValue,
            sceneQuality: .make(rawValue: dto.sceneQuality.rawValue),
            findings: dto.observations.map { suggested($0, frameId: frameId, isFixture: dto.isFixture) },
            notSeenInFrame: dto.notSeenInFrame.map { .make(rawValue: $0.rawValue) },
            notices: dto.notices.map { .make(rawValue: $0.rawValue) }
        )
    }

    static func suggested(_ dto: Components.Schemas.SuggestedObservation, frameId: UUID, isFixture: Bool) -> Finding {
        Finding(
            id: uuid(dto.id),
            featureType: .make(rawValue: dto.featureType.rawValue),
            visibility: .make(rawValue: dto.visibility.rawValue),
            region: dto.regionHint.flatMap { RegionBox(bbox: $0.bbox) },
            attributes: attributes(dto.attributes),
            limitations: dto.limitations.map { .make(rawValue: $0.rawValue) },
            origin: .make(rawValue: dto.origin.rawValue),
            reviewState: .make(rawValue: dto.reviewState.rawValue),
            publicationState: .make(rawValue: dto.publicationState.rawValue),
            isFixture: isFixture,
            evidenceFrameId: frameId
        )
    }

    static func finding(_ dto: Components.Schemas.Observation) -> Finding {
        Finding(
            id: uuid(dto.id),
            featureType: .make(rawValue: dto.featureType.rawValue),
            visibility: dto.visibility.map { .make(rawValue: $0.rawValue) },
            region: dto.regionHint.flatMap { RegionBox(bbox: $0.bbox) },
            attributes: attributes(dto.attributes),
            limitations: dto.limitations.map { .make(rawValue: $0.rawValue) },
            origin: .make(rawValue: dto.origin.rawValue),
            reviewState: .make(rawValue: dto.reviewState.rawValue),
            publicationState: .make(rawValue: dto.publicationState.rawValue),
            isFixture: dto.isFixture,
            evidenceFrameId: dto.evidenceFrameId.flatMap(UUID.init(uuidString:)),
            placeId: dto.placeId.flatMap(UUID.init(uuidString:)),
            checkpointId: dto.checkpointId.flatMap(UUID.init(uuidString:)),
            placementMethod: dto.placementMethod.flatMap { $0.rawValue.isEmpty ? nil : .make(rawValue: $0.rawValue) }
        )
    }

    static func scanDetail(_ dto: Components.Schemas.ScanDetail) -> ScanDetail {
        ScanDetail(
            id: uuid(dto.id),
            placeId: dto.placeId.flatMap(UUID.init(uuidString:)),
            checkpointId: dto.checkpointId.flatMap(UUID.init(uuidString:)),
            status: dto.status.rawValue,
            retentionUntil: dto.retentionUntil,
            frames: dto.frames.map { frame in
                ScanFrame(
                    id: uuid(frame.id), clientFrameId: uuid(frame.clientFrameId), mediaId: uuid(frame.mediaId),
                    capturedAt: frame.capturedAt, imageWidth: frame.imageWidth, imageHeight: frame.imageHeight,
                    isFixture: frame.analyses.contains { $0.isFixture }
                )
            },
            findings: dto.observations.map(finding)
        )
    }

    // MARK: Attributes

    /// The model-facing subset (suggestions carry no human-only keys).
    static func attributes(_ dto: Components.Schemas.FeatureAttributes) -> FindingAttributes {
        FindingAttributes(
            visibleStepCount: dto.visibleStepCount,
            allStepsVisible: dto.allStepsVisible,
            handrailLeft: dto.handrailLeft.flatMap { HandrailPresence(rawValue: $0.rawValue) },
            handrailRight: dto.handrailRight.flatMap { HandrailPresence(rawValue: $0.rawValue) },
            sides: dto.sides.flatMap { HandrailSides(rawValue: $0.rawValue) },
            doorOperation: dto.doorOperation.flatMap { DoorOperation(rawValue: $0.rawValue) },
            condition: dto.condition.flatMap { SurfaceCondition(rawValue: $0.rawValue) },
            kind: dto.kind.flatMap { ObstructionKind(rawValue: $0.rawValue) },
            blocksPassage: dto.blocksPassage.flatMap { BlocksPassage(rawValue: $0.rawValue) }
        )
    }

    static func attributes(_ dto: Components.Schemas.ObservationAttributes) -> FindingAttributes {
        FindingAttributes(
            visibleStepCount: dto.visibleStepCount,
            allStepsVisible: dto.allStepsVisible,
            handrailLeft: dto.handrailLeft.flatMap { HandrailPresence(rawValue: $0.rawValue) },
            handrailRight: dto.handrailRight.flatMap { HandrailPresence(rawValue: $0.rawValue) },
            sides: dto.sides.flatMap { HandrailSides(rawValue: $0.rawValue) },
            doorOperation: dto.doorOperation.flatMap { DoorOperation(rawValue: $0.rawValue) },
            condition: dto.condition.flatMap { SurfaceCondition(rawValue: $0.rawValue) },
            kind: dto.kind.flatMap { ObstructionKind(rawValue: $0.rawValue) },
            blocksPassage: dto.blocksPassage.flatMap { BlocksPassage(rawValue: $0.rawValue) },
            stepFreeRoute: dto.stepFreeRoute.flatMap { StepFreeRoute(rawValue: $0.rawValue) },
            via: dto.via.flatMap { StepFreeVia(rawValue: $0.rawValue) },
            status: dto.status.flatMap { OperationalStatus(rawValue: $0.rawValue) },
            designated: dto.designated.flatMap { $0.rawValue == "yes" ? true : nil },
            clear: dto.clear.flatMap { $0.rawValue == "yes" ? true : nil },
            levelCount: dto.levelCount,
            accessibleRestroomAbsent: dto.accessibleRestroomAbsent,
            seatingAbsent: dto.seatingAbsent
        )
    }

    /// Domain → request attributes. `nil` members are omitted (the server keeps "not determined").
    static func attributesDTO(_ a: FindingAttributes) -> Components.Schemas.ObservationAttributes {
        typealias A = Components.Schemas.ObservationAttributes
        return A(
            visibleStepCount: a.visibleStepCount,
            allStepsVisible: a.allStepsVisible,
            handrailLeft: a.handrailLeft.flatMap { A.HandrailLeftPayload(rawValue: $0.rawValue) },
            handrailRight: a.handrailRight.flatMap { A.HandrailRightPayload(rawValue: $0.rawValue) },
            sides: a.sides.flatMap { A.SidesPayload(rawValue: $0.rawValue) },
            doorOperation: a.doorOperation.flatMap { A.DoorOperationPayload(rawValue: $0.rawValue) },
            condition: a.condition.flatMap { A.ConditionPayload(rawValue: $0.rawValue) },
            kind: a.kind.flatMap { A.KindPayload(rawValue: $0.rawValue) },
            blocksPassage: a.blocksPassage.flatMap { A.BlocksPassagePayload(rawValue: $0.rawValue) },
            stepFreeRoute: a.stepFreeRoute.flatMap { A.StepFreeRoutePayload(rawValue: $0.rawValue) },
            via: a.via.flatMap { A.ViaPayload(rawValue: $0.rawValue) },
            status: a.status.flatMap { A.StatusPayload(rawValue: $0.rawValue) },
            designated: a.designated == true ? .yes : nil,
            clear: a.clear == true ? .yes : nil,
            levelCount: a.levelCount,
            accessibleRestroomAbsent: a.accessibleRestroomAbsent,
            seatingAbsent: a.seatingAbsent
        )
    }

    static func featureTypeDTO(_ type: FeatureType) throws -> Components.Schemas.FeatureType {
        guard let dto = Components.Schemas.FeatureType(rawValue: type.rawValue) else {
            throw InvalidRequestValue(field: "featureType", value: type.rawValue)
        }
        return dto
    }

    // MARK: Requests

    static func frameMetaDTO(_ meta: FrameMetadata) throws -> Components.Schemas.FrameMeta {
        guard let orientation = Components.Schemas.FrameOrientation(rawValue: meta.orientation) else {
            throw InvalidRequestValue(field: "orientation", value: meta.orientation)
        }
        return Components.Schemas.FrameMeta(
            clientFrameId: meta.clientFrameId.uuidString.lowercased(),
            capturedAt: meta.capturedAt,
            orientation: orientation,
            imageWidth: meta.imageWidth,
            imageHeight: meta.imageHeight,
            sensorWidth: meta.sensorWidth,
            sensorHeight: meta.sensorHeight,
            cameraIntrinsics: meta.cameraIntrinsics,
            trackingState: meta.trackingState.flatMap(Components.Schemas.TrackingState.init(rawValue:)),
            hasSceneDepth: meta.hasSceneDepth,
            checkpointTypeHint: meta.checkpointTypeHint.flatMap { Components.Schemas.CheckpointType(rawValue: $0.rawValue) },
            deviceLocation: meta.deviceLocation.map {
                Components.Schemas.LatLonWithAccuracy(lat: $0.coordinate.lat, lon: $0.coordinate.lon, accuracyM: $0.accuracyM)
            }
        )
    }

    static func reviewDTO(_ request: ReviewRequest) throws -> Components.Schemas.ReviewObservationRequest {
        Components.Schemas.ReviewObservationRequest(
            action: .init(rawValue: request.action.rawValue)!,
            featureType: try request.featureType.map(featureTypeDTO),
            attributes: request.attributes.map(attributesDTO),
            placeId: request.placeId.map(id),
            checkpointId: request.checkpointId.map(id)
        )
    }

    static func manualDTO(_ manual: ManualFinding) throws -> Components.Schemas.CreateManualObservationRequest {
        Components.Schemas.CreateManualObservationRequest(
            featureType: try featureTypeDTO(manual.featureType),
            attributes: attributesDTO(manual.attributes.restricted(to: manual.featureType)),
            placeId: manual.placeId.map(id),
            checkpointId: manual.checkpointId.map(id),
            evidenceFrameId: manual.evidenceFrameId.map(id),
            bbox: manual.region?.bbox,
            observedAt: manual.observedAt
        )
    }

    static func anchorDTO(_ record: AnchorPlacementRecord) throws -> Components.Schemas.RecordAnchorRequest {
        guard let kind = Components.Schemas.SpatialFrameKind(rawValue: record.frameKind) else {
            throw InvalidRequestValue(field: "frameKind", value: record.frameKind)
        }
        guard let method = Components.Schemas.PlacementMethod(rawValue: record.placementMethod.rawValue) else {
            throw InvalidRequestValue(field: "placementMethod", value: record.placementMethod.rawValue)
        }
        return Components.Schemas.RecordAnchorRequest(
            frameKind: kind,
            frameRef: record.frameRef,
            transform: record.transform,
            placementMethod: method,
            trackingState: record.trackingState.flatMap(Components.Schemas.TrackingState.init(rawValue:)),
            deviceModel: record.deviceModel
        )
    }

    static func publishDTO(_ request: PublishRequest) -> Components.Schemas.PublishScanRequest {
        Components.Schemas.PublishScanRequest(
            observationIds: request.observationIds.map(id),
            mediaIds: request.mediaIds.isEmpty ? nil : request.mediaIds.map(id),
            attestation: .init(
                hadPermissionToCapture: request.attestation.hadPermissionToCapture,
                noIdentifiablePeople: request.attestation.noIdentifiablePeople,
                notASensitiveSpace: request.attestation.notASensitiveSpace
            ),
            placeId: request.placeId.map(id),
            checkpointId: request.checkpointId.map(id)
        )
    }

    static func createPlaceDTO(_ place: NewPlace) throws -> Components.Schemas.CreatePlaceRequest {
        guard let category = Components.Schemas.PlaceCategory(rawValue: place.category.rawValue) else {
            throw InvalidRequestValue(field: "category", value: place.category.rawValue)
        }
        let source: Components.Schemas.CreatePlaceRequest.LocationPayload.SourcePayload = place.source == .mapPin ? .mapPin : .gpsCapture
        return Components.Schemas.CreatePlaceRequest(
            name: place.name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            location: .init(lat: place.location.lat, lon: place.location.lon, accuracyM: place.accuracyM, source: source),
            // Only the Apple Place ID is sent — never MapKit names, addresses or other MapKit data (ADR-011).
            externalRef: place.applePlaceID.map { .init(provider: .appleMaps, id: $0) },
            confirmNotDuplicate: place.confirmNotDuplicate ? true : nil
        )
    }

    static func createCheckpointDTO(_ checkpoint: NewCheckpoint) throws -> Components.Schemas.CreateCheckpointRequest {
        guard let type = Components.Schemas.CreateCheckpointRequest._TypePayload(rawValue: checkpoint.type.rawValue) else {
            throw InvalidRequestValue(field: "type", value: checkpoint.type.rawValue)
        }
        return Components.Schemas.CreateCheckpointRequest(
            _type: type,
            name: checkpoint.name.trimmingCharacters(in: .whitespacesAndNewlines),
            floorLevelIndex: checkpoint.floorLevelIndex,
            floorLabel: checkpoint.floorLabel.flatMap { $0.isEmpty ? nil : $0 },
            isPrimaryEntrance: checkpoint.type == .entrance ? checkpoint.isPrimaryEntrance : nil,
            onMainRoute: checkpoint.onMainRoute,
            location: checkpoint.location.map { .init(lat: $0.coordinate.lat, lon: $0.coordinate.lon, accuracyM: $0.accuracyM) }
        )
    }

    // MARK: Raw bodies (see ResponseCapture)

    /// `PublishScanResponse`, decoded with skip codes as open strings.
    struct RawPublishResponse: Decodable {
        struct Skip: Decodable {
            var id: String
            var code: String
        }

        var published: [String]
        var skipped: [Skip]
        var publishedMediaIds: [String]?
        var skippedMediaIds: [String]?
    }

    static func publishResult(_ raw: RawPublishResponse) -> PublishResult {
        PublishResult(
            published: raw.published.map(uuid),
            skipped: raw.skipped.map { PublishSkip(id: uuid($0.id), code: .make(rawValue: $0.code)) },
            publishedMediaIds: (raw.publishedMediaIds ?? []).map(uuid),
            skippedMediaIds: (raw.skippedMediaIds ?? []).map(uuid)
        )
    }

    static func duplicateCandidates(_ problem: RawProblem?) -> [DuplicateCandidate] {
        (problem?.candidates ?? []).map {
            DuplicateCandidate(
                id: uuid($0.id), name: $0.name, category: .make(rawValue: $0.category),
                location: Coordinate(lat: $0.location.lat, lon: $0.location.lon), distanceM: $0.distanceM
            )
        }
    }

    static func id(_ uuid: UUID) -> String { uuid.uuidString.lowercased() }
}
