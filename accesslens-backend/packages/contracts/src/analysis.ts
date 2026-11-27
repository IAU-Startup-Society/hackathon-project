/**
 * Scans and keyframe analysis — contract v0 (07 §4.6, §5.3).
 * The canonical analysis (`keyframe-analysis` v1.0) is what provider adapters must produce;
 * `KeyframeAnalysisResponse` is what `POST /v1/scans/{scanId}/frames` returns to clients.
 */
import { z } from 'zod';
import { LatLonWithAccuracy, Timestamp, Uuid } from './common.js';
import { Observation } from './observations.js';
import {
  AiFeatureType,
  AnalysisNotice,
  AnalysisProvider,
  AnalysisStatus,
  BLOCKS_PASSAGE,
  CheckpointType,
  DeviceTier,
  DOOR_OPERATIONS,
  FeatureType,
  FeatureVisibility,
  FrameOrientation,
  HANDRAIL_PRESENCE,
  HANDRAIL_SIDES,
  Limitation,
  ObservationOrigin,
  OBSTRUCTION_KINDS,
  PublicationState,
  ReviewState,
  SCAN_STATUSES,
  SCENE_QUALITIES,
  SCENE_TYPES,
  SceneQuality,
  SceneType,
  SURFACE_CONDITIONS,
  TrackingState,
} from './registry.js';

export const ANALYSIS_SCHEMA_VERSION = '1.0';
export const ANALYSIS_PROMPT_VERSION = 'kf-2026.11-1';
/** Upload limits for one keyframe (07 §3.3). */
export const KEYFRAME_MAX_BYTES = 1_500_000;
export const KEYFRAME_MAX_LONG_EDGE_PX = 2048;
/** Provider deadline (ADR-012). */
export const ANALYSIS_DEADLINE_MS = 18_000;
/** Multipart part names for `POST /v1/scans/{scanId}/frames`. */
export const FRAME_IMAGE_PART = 'image';
export const FRAME_META_PART = 'meta';

// ── POST /v1/scans ───────────────────────────────────────────────────────────

export const CreateScanRequest = z.object({
  placeId: Uuid.optional(),
  checkpointId: Uuid.optional(),
  deviceTier: DeviceTier,
  appVersion: z.string().min(1).max(32),
  /** Client-generated per ARSession run; diagnostic only. */
  arSessionId: Uuid.optional(),
}).meta({ id: 'CreateScanRequest' });
export type CreateScanRequest = z.infer<typeof CreateScanRequest>;

export const ScanCreated = z.object({
  id: Uuid,
  /** Unpublished scan data is purged after this time. */
  retentionUntil: Timestamp,
}).meta({ id: 'ScanCreated' });
export type ScanCreated = z.infer<typeof ScanCreated>;

export const ScanIdParams = z.object({
  scanId: Uuid,
});
export type ScanIdParams = z.infer<typeof ScanIdParams>;

// ── POST /v1/scans/{scanId}/frames (multipart: `image` JPEG + `meta` JSON) ────

export const FrameMeta = z.object({
  /** Idempotency key: the same (scanId, clientFrameId) returns the stored analysis. */
  clientFrameId: Uuid,
  capturedAt: Timestamp,
  /** Rotation the client applied before upload; the uploaded image is upright. */
  orientation: FrameOrientation,
  /** Size of the uploaded, oriented JPEG. */
  imageWidth: z.number().int().min(1).max(KEYFRAME_MAX_LONG_EDGE_PX),
  imageHeight: z.number().int().min(1).max(KEYFRAME_MAX_LONG_EDGE_PX),
  /** Size of `ARFrame.capturedImage` that the intrinsics refer to. */
  sensorWidth: z.number().int().min(1).optional(),
  sensorHeight: z.number().int().min(1).optional(),
  /** 3×3 row-major intrinsics of the original sensor image; optional, for evaluation only. */
  cameraIntrinsics: z.array(z.number()).min(9).max(9).optional(),
  trackingState: TrackingState.optional(),
  hasSceneDepth: z.boolean().optional(),
  /** User-chosen hint, passed to the model labelled as a hint. */
  checkpointTypeHint: CheckpointType.optional(),
  /** Optional; used only to suggest nearby places. */
  deviceLocation: LatLonWithAccuracy.optional(),
}).meta({ id: 'FrameMeta' });
export type FrameMeta = z.infer<typeof FrameMeta>;

/** Normalised region in the uploaded upright image: [x0, y0, x1, y1] in 0…1, origin top-left. */
const regionHintShape = {
  space: z.enum(['normalized_oriented_image']),
  bbox: z.array(z.number().min(0).max(1)).min(4).max(4),
};
export const RegionHint = z.object(regionHintShape).meta({ id: 'RegionHint' });
/** Nullable region hint, inline on purpose (see the note on attributeFields). */
export const NullableRegionHint = z.object(regionHintShape).nullable();
export type RegionHint = z.infer<typeof RegionHint>;

// Nullable attribute enums are inline (fresh z.enum, no component id): zod-to-openapi 9.1 would otherwise make the
// shared enum component nullable for every user. Swift gets nested enum types for these.
const attributeFields = {
  visibleStepCount: z.number().int().min(1).max(60).nullable().optional(),
  allStepsVisible: z.boolean().nullable().optional(),
  handrailLeft: z.enum(HANDRAIL_PRESENCE).nullable().optional(),
  handrailRight: z.enum(HANDRAIL_PRESENCE).nullable().optional(),
  sides: z.enum(HANDRAIL_SIDES).nullable().optional(),
  doorOperation: z.enum(DOOR_OPERATIONS).nullable().optional(),
  condition: z.enum(SURFACE_CONDITIONS).nullable().optional(),
  kind: z.enum(OBSTRUCTION_KINDS).nullable().optional(),
  blocksPassage: z.enum(BLOCKS_PASSAGE).nullable().optional(),
};

/** Attributes the model may report (07 §5.3). Absent or `null` = not determined. */
export const FeatureAttributes = z.object(attributeFields).meta({ id: 'FeatureAttributes' });
export type FeatureAttributes = z.infer<typeof FeatureAttributes>;

/** One AI suggestion as returned to the client. Always private and `suggested` until a human acts. */
export const SuggestedObservation = z.object({
  id: Uuid,
  featureType: FeatureType,
  /** How visible the feature is in the frame (model output). */
  visibility: FeatureVisibility,
  regionHint: NullableRegionHint,
  attributes: FeatureAttributes,
  limitations: z.array(Limitation),
  origin: ObservationOrigin,
  reviewState: ReviewState,
  /** Publication state of the observation (DB `observations.visibility`). */
  publicationState: PublicationState,
}).meta({ id: 'SuggestedObservation' });
export type SuggestedObservation = z.infer<typeof SuggestedObservation>;

export const KeyframeAnalysisResponse = z.object({
  frameId: Uuid,
  analysisId: Uuid,
  status: AnalysisStatus,
  provider: AnalysisProvider,
  model: z.string(),
  promptVersion: z.string(),
  schemaVersion: z.string(),
  /** True when produced by the fixture provider; the app shows a "Recorded demo result" badge. */
  isFixture: z.boolean(),
  latencyMs: z.number().int().min(0),
  sceneType: SceneType,
  sceneQuality: SceneQuality,
  observations: z.array(SuggestedObservation),
  /** Checklist features the model did not report — computed by the server; never proof of absence. */
  notSeenInFrame: z.array(FeatureType),
  notices: z.array(AnalysisNotice),
}).meta({ id: 'KeyframeAnalysisResponse' });
export type KeyframeAnalysisResponse = z.infer<typeof KeyframeAnalysisResponse>;

// ── Canonical provider output `keyframe-analysis` v1.0 (07 §5.3) — server-internal ──
// Strict: unknown keys are rejected. Bounds are enforced here, never assumed from the provider.

export const CanonicalRegionHint = z.strictObject({
  space: z.literal('normalized_oriented_image'),
  bbox: z.array(z.number().min(0).max(1)).min(4).max(4),
});

export const CanonicalFeatureAttributes = z.strictObject(attributeFields);

export const CanonicalObservation = z.strictObject({
  featureType: AiFeatureType,
  visibility: FeatureVisibility,
  regionHint: CanonicalRegionHint.nullable(),
  attributes: CanonicalFeatureAttributes,
  limitations: z.array(Limitation).max(6),
});
export type CanonicalObservation = z.infer<typeof CanonicalObservation>;

export const KeyframeAnalysisV1 = z.strictObject({
  schemaVersion: z.literal(ANALYSIS_SCHEMA_VERSION),
  sceneType: SceneType,
  sceneQuality: SceneQuality,
  observations: z.array(CanonicalObservation).max(20),
});
export type KeyframeAnalysisV1 = z.infer<typeof KeyframeAnalysisV1>;

// ── GET /v1/scans/{scanId} (owner only) — Phase 02, additive ─────────────────

export const AnalysisSummary = z.object({
  id: Uuid,
  status: AnalysisStatus,
  provider: AnalysisProvider,
  model: z.string(),
  promptVersion: z.string(),
  isFixture: z.boolean(),
  latencyMs: z.number().int().min(0).nullable(),
  sceneType: z.enum(SCENE_TYPES).nullable(),
  sceneQuality: z.enum(SCENE_QUALITIES).nullable(),
  /** Problem code of a failed analysis, e.g. `analysis_timeout`. */
  errorCode: z.string().nullable(),
  createdAt: Timestamp,
}).meta({ id: 'AnalysisSummary' });
export type AnalysisSummary = z.infer<typeof AnalysisSummary>;

export const ScanFrameSummary = z.object({
  id: Uuid,
  clientFrameId: Uuid,
  capturedAt: Timestamp,
  imageWidth: z.number().int(),
  imageHeight: z.number().int(),
  orientation: FrameOrientation,
  /** The stored, metadata-free keyframe (private until published). */
  mediaId: Uuid,
  analyses: z.array(AnalysisSummary),
}).meta({ id: 'ScanFrameSummary' });
export type ScanFrameSummary = z.infer<typeof ScanFrameSummary>;

export const ScanDetail = z.object({
  id: Uuid,
  placeId: Uuid.nullable(),
  checkpointId: Uuid.nullable(),
  deviceTier: DeviceTier,
  status: z.enum(SCAN_STATUSES),
  retentionUntil: Timestamp,
  createdAt: Timestamp,
  frames: z.array(ScanFrameSummary),
  observations: z.array(Observation),
}).meta({ id: 'ScanDetail' });
export type ScanDetail = z.infer<typeof ScanDetail>;
