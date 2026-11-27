/**
 * Observations and spatial anchors (06 §4.5–4.6, 07 §4.7) — Phase 02, additive to contract v0.
 * Enum registries here are shared with the database CHECK constraints (migration 0004_p02_lens).
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';
import {
  BLOCKS_PASSAGE,
  DOOR_OPERATIONS,
  type FeatureType,
  FeatureType as FeatureTypeSchema,
  FEATURE_VISIBILITIES,
  HANDRAIL_PRESENCE,
  HANDRAIL_SIDES,
  Limitation,
  ObservationOrigin,
  OBSTRUCTION_KINDS,
  PublicationState,
  ReviewState,
  SURFACE_CONDITIONS,
  TEMPORAL_CLASSES,
  TrackingState,
} from './registry.js';

/** `observations.attributes_schema_version` for attributes validated by ObservationAttributes. */
export const OBSERVATION_ATTRIBUTES_SCHEMA_VERSION = '1.0';

export const SPATIAL_FRAME_KINDS = ['ar_session', 'ar_world_map', 'venue_local', 'wgs84'] as const;
export const SpatialFrameKind = z.enum(SPATIAL_FRAME_KINDS).meta({ id: 'SpatialFrameKind' });
export type SpatialFrameKind = z.infer<typeof SpatialFrameKind>;

export const PLACEMENT_METHODS = ['auto_depth', 'auto_raycast', 'user_tap', 'map_pin'] as const;
export const PlacementMethod = z.enum(PLACEMENT_METHODS).meta({ id: 'PlacementMethod' });
export type PlacementMethod = z.infer<typeof PlacementMethod>;

export const TemporalClass = z.enum(TEMPORAL_CLASSES).meta({ id: 'TemporalClass' });
export type TemporalClass = z.infer<typeof TemporalClass>;

// ── Attributes (07 §5.2) ─────────────────────────────────────────────────────

export const STEP_FREE_ANSWERS = ['yes', 'no'] as const;
export const STEP_FREE_VIA = ['level', 'ramp', 'platform_lift', 'elevator'] as const;
export const LIFT_STATUSES = ['operational', 'out_of_service'] as const;
export const DESIGNATED_VALUES = ['yes'] as const;

/** Attributes only a person may set (07 §5.2 "human only"); dropped if a model ever returns them. */
export const HUMAN_ONLY_ATTRIBUTES = ['stepFreeRoute', 'via', 'status', 'designated'] as const;
export type HumanOnlyAttribute = (typeof HUMAN_ONLY_ATTRIBUTES)[number];

/** Which attribute keys apply to which feature type (07 §5.2). Others are dropped. */
export const FEATURE_ATTRIBUTE_KEYS: Record<FeatureType, readonly string[]> = {
  entrance: ['stepFreeRoute', 'via'],
  stairs: ['visibleStepCount', 'allStepsVisible', 'handrailLeft', 'handrailRight'],
  step: ['visibleStepCount'],
  threshold: [],
  ramp: ['handrailLeft', 'handrailRight'],
  curb_ramp: [],
  raised_curb: [],
  door: ['doorOperation'],
  handrail: ['sides'],
  elevator: ['status'],
  platform_lift: ['status'],
  escalator: [],
  passage: [],
  passage_narrowing: [],
  surface: ['condition'],
  obstruction: ['kind', 'blocksPassage'],
  seating: [],
  accessible_restroom: ['designated'],
  accessible_parking: [],
  route_check: ['clear'],
  place_survey: ['levelCount', 'accessibleRestroomAbsent', 'seatingAbsent'],
};

/** Default temporal class per feature type (07 §5.2). */
export function defaultTemporalClass(featureType: FeatureType): TemporalClass {
  if (featureType === 'obstruction') return 'temporary';
  if (featureType === 'route_check') return 'route_check';
  return 'structural';
}

/**
 * All observation attributes: the visual ones the model may report (FeatureAttributes) plus the
 * human-only ones. Absent or `null` = not determined. Nullable enums are inline (see analysis.ts).
 */
export const ObservationAttributes = z.object({
  visibleStepCount: z.number().int().min(1).max(60).nullable().optional(),
  allStepsVisible: z.boolean().nullable().optional(),
  handrailLeft: z.enum(HANDRAIL_PRESENCE).nullable().optional(),
  handrailRight: z.enum(HANDRAIL_PRESENCE).nullable().optional(),
  sides: z.enum(HANDRAIL_SIDES).nullable().optional(),
  doorOperation: z.enum(DOOR_OPERATIONS).nullable().optional(),
  condition: z.enum(SURFACE_CONDITIONS).nullable().optional(),
  kind: z.enum(OBSTRUCTION_KINDS).nullable().optional(),
  blocksPassage: z.enum(BLOCKS_PASSAGE).nullable().optional(),
  /** Entrance: is there a step-free route through it? Human answer only (the step-free question). */
  stepFreeRoute: z.enum(STEP_FREE_ANSWERS).nullable().optional(),
  /** Entrance: how the step-free route works. Human only. */
  via: z.enum(STEP_FREE_VIA).nullable().optional(),
  /** Elevator / platform lift operational status. Human only. */
  status: z.enum(LIFT_STATUSES).nullable().optional(),
  /** Accessible restroom designation, confirmed by a person. */
  designated: z.enum(DESIGNATED_VALUES).nullable().optional(),
  /** route_check: the route was checked clear (human statement). */
  clear: z.enum(['yes']).nullable().optional(),
  /** place_survey (human only). */
  levelCount: z.number().int().min(1).max(200).nullable().optional(),
  accessibleRestroomAbsent: z.boolean().nullable().optional(),
  seatingAbsent: z.boolean().nullable().optional(),
}).meta({ id: 'ObservationAttributes' });
export type ObservationAttributes = z.infer<typeof ObservationAttributes>;

/** Keeps only the attribute keys that apply to `featureType`; drops `undefined` values. */
export function filterAttributes(featureType: FeatureType, attributes: ObservationAttributes): ObservationAttributes {
  const allowed = new Set(FEATURE_ATTRIBUTE_KEYS[featureType]);
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(attributes)) if (allowed.has(k) && v !== undefined) out[k] = v;
  return out as ObservationAttributes;
}

// ── Observation (owner view of a draft, or a published one) ──────────────────

export const REGION_SOURCES = ['model', 'user'] as const;

export const Observation = z.object({
  id: Uuid,
  placeId: Uuid.nullable(),
  checkpointId: Uuid.nullable(),
  scanId: Uuid.nullable(),
  /** The scan frame whose image is the evidence for `regionHint`. */
  evidenceFrameId: Uuid.nullable(),
  analysisId: Uuid.nullable(),
  featureType: FeatureTypeSchema,
  /** How visible the feature was to the model; `null` for manual observations. */
  visibility: z.enum(FEATURE_VISIBILITIES).nullable(),
  regionHint: z
    .object({
      space: z.enum(['normalized_oriented_image']),
      bbox: z.array(z.number().min(0).max(1)).min(4).max(4),
    })
    .nullable(),
  regionSource: z.enum(REGION_SOURCES).nullable(),
  attributes: ObservationAttributes,
  limitations: z.array(Limitation),
  origin: ObservationOrigin,
  reviewState: ReviewState,
  publicationState: PublicationState,
  temporalClass: TemporalClass,
  observedAt: Timestamp,
  confirmedAt: Timestamp.nullable(),
  publishedAt: Timestamp.nullable(),
  /** Placement method of the latest anchor record, if any (diagnostic; anchors are session-local). */
  placementMethod: z.enum(PLACEMENT_METHODS).nullable(),
  isFixture: z.boolean(),
}).meta({ id: 'Observation' });
export type Observation = z.infer<typeof Observation>;

export const ObservationIdParams = z.object({ observationId: Uuid });
export type ObservationIdParams = z.infer<typeof ObservationIdParams>;

// ── PATCH /v1/observations/{observationId} ───────────────────────────────────

export const REVIEW_ACTIONS = ['confirm', 'correct', 'reject'] as const;

/**
 * Owner review of an unpublished observation. `confirm` keeps the suggested type and visual
 * attributes (it may add human-only answers such as `stepFreeRoute` and set place/checkpoint);
 * `correct` changes the type and/or attributes; `reject` dismisses it. Published → 409 stale_state.
 */
export const ReviewObservationRequest = z.object({
  action: z.enum(REVIEW_ACTIONS),
  featureType: FeatureTypeSchema.optional(),
  /** Merged into the stored attributes; `null` clears a value. Non-applicable keys are dropped. */
  attributes: ObservationAttributes.optional(),
  placeId: Uuid.optional(),
  checkpointId: Uuid.optional(),
  temporalClass: TemporalClass.optional(),
}).meta({ id: 'ReviewObservationRequest' });
export type ReviewObservationRequest = z.infer<typeof ReviewObservationRequest>;

// ── POST /v1/scans/{scanId}/observations (manual entry, any signed-in owner) ─

export const CreateManualObservationRequest = z.object({
  featureType: FeatureTypeSchema,
  attributes: ObservationAttributes.optional(),
  placeId: Uuid.optional(),
  checkpointId: Uuid.optional(),
  /** Optional evidence: a frame of this scan and a box drawn by the person. */
  evidenceFrameId: Uuid.optional(),
  bbox: z.array(z.number().min(0).max(1)).min(4).max(4).optional(),
  observedAt: Timestamp.optional(),
}).meta({ id: 'CreateManualObservationRequest' });
export type CreateManualObservationRequest = z.infer<typeof CreateManualObservationRequest>;

// ── POST /v1/observations/{observationId}/anchors (diagnostic, 06 §4.5) ──────

export const RecordAnchorRequest = z.object({
  /** MVP: `ar_session` only (session-local, never re-rendered elsewhere). */
  frameKind: SpatialFrameKind,
  /** The client's arSessionId for `ar_session`. */
  frameRef: z.string().min(1).max(100),
  /** 4×4 column-major transform in the AR session world frame (metres). */
  transform: z.array(z.number()).min(16).max(16),
  placementMethod: PlacementMethod,
  trackingState: TrackingState.optional(),
  /** e.g. "iPhone14,5". No device identifiers. */
  deviceModel: z.string().min(1).max(64).optional(),
}).meta({ id: 'RecordAnchorRequest' });
export type RecordAnchorRequest = z.infer<typeof RecordAnchorRequest>;

export const AnchorRecorded = z.object({
  id: Uuid,
  observationId: Uuid,
  placementMethod: PlacementMethod,
}).meta({ id: 'AnchorRecorded' });
export type AnchorRecorded = z.infer<typeof AnchorRecorded>;

// ── POST /v1/scans/{scanId}/publish (contributor) ────────────────────────────

export const PUBLISH_SKIP_CODES = [
  'not_found',
  'not_reviewed',
  'rejected',
  'already_published',
  'no_place',
  'checkpoint_mismatch',
  /** Fixture/recorded results never reach a real (non-fixture) place. */
  'fixture_data',
] as const;

export const PublishAttestation = z.object({
  hadPermissionToCapture: z.literal(true),
  noIdentifiablePeople: z.literal(true),
  notASensitiveSpace: z.literal(true),
}).meta({ id: 'PublishAttestation' });
export type PublishAttestation = z.infer<typeof PublishAttestation>;

export const PublishScanRequest = z.object({
  observationIds: z.array(Uuid).min(1).max(50),
  /** Evidence images (frame media of this scan) to make public with the observations. */
  mediaIds: z.array(Uuid).max(50).optional(),
  attestation: PublishAttestation,
  /** Applied to observations that have no place/checkpoint yet. */
  placeId: Uuid.optional(),
  checkpointId: Uuid.optional(),
}).meta({ id: 'PublishScanRequest' });
export type PublishScanRequest = z.infer<typeof PublishScanRequest>;

export const PublishSkip = z.object({
  id: Uuid,
  code: z.enum(PUBLISH_SKIP_CODES),
}).meta({ id: 'PublishSkip' });

export const PublishScanResponse = z.object({
  published: z.array(Uuid),
  skipped: z.array(PublishSkip),
  publishedMediaIds: z.array(Uuid),
  skippedMediaIds: z.array(Uuid),
}).meta({ id: 'PublishScanResponse' });
export type PublishScanResponse = z.infer<typeof PublishScanResponse>;
