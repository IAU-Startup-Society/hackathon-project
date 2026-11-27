/**
 * Phase 02 tables (Lens + AI), created by the hand-written migration drizzle/0004_p02_lens.sql.
 * Normative DDL: docs/accesslens/06-data-model.md §4.4–4.6 and the trust constraints in §5.
 * These definitions are for queries only — the migration is the source of truth for the DDL
 * (CHECK constraints live there; PARALLEL-WORK §4 forbids the non-custom `drizzle-kit generate`).
 * Spatial columns are read/written through raw SQL.
 */
import { type AnyPgColumn, bigint, boolean, integer, jsonb, pgTable, real, text, timestamp, uuid } from 'drizzle-orm/pg-core';
import { bytea, geographyPoint } from './columns.js';
import { checkpoints, places, users } from './schema.js';

const tstz = (name: string) => timestamp(name, { withTimezone: true, mode: 'date' });
const createdAt = () => tstz('created_at').notNull().defaultNow();

export const scans = pgTable('scans', {
  id: uuid('id').primaryKey(),
  ownerId: uuid('owner_id')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  placeId: uuid('place_id').references(() => places.id),
  checkpointId: uuid('checkpoint_id').references(() => checkpoints.id),
  deviceTier: text('device_tier').notNull(),
  appVersion: text('app_version').notNull(),
  arSessionId: uuid('ar_session_id'),
  status: text('status').notNull().default('open'),
  retentionUntil: tstz('retention_until').notNull(),
  createdAt: createdAt(),
});

export const mediaAssets = pgTable('media_assets', {
  id: uuid('id').primaryKey(),
  ownerId: uuid('owner_id')
    .notNull()
    .references(() => users.id),
  kind: text('kind').notNull(),
  storageKey: text('storage_key').notNull().unique(),
  mimeType: text('mime_type').notNull(),
  byteSize: bigint('byte_size', { mode: 'number' }).notNull(),
  width: integer('width'),
  height: integer('height'),
  sha256: bytea('sha256'),
  status: text('status').notNull().default('pending_upload'),
  visibility: text('visibility').notNull().default('private'),
  metadataStripped: boolean('metadata_stripped').notNull().default(false),
  redactionStatus: text('redaction_status').notNull().default('pending'),
  capturedAt: tstz('captured_at'),
  placeId: uuid('place_id').references(() => places.id),
  retentionUntil: tstz('retention_until'),
  isFixture: boolean('is_fixture').notNull().default(false),
  deletedAt: tstz('deleted_at'),
  createdAt: createdAt(),
});

export const scanFrames = pgTable('scan_frames', {
  id: uuid('id').primaryKey(),
  scanId: uuid('scan_id')
    .notNull()
    .references(() => scans.id, { onDelete: 'cascade' }),
  mediaAssetId: uuid('media_asset_id')
    .notNull()
    .references(() => mediaAssets.id),
  clientFrameId: uuid('client_frame_id').notNull(),
  capturedAt: tstz('captured_at').notNull(),
  imageWidth: integer('image_width').notNull(),
  imageHeight: integer('image_height').notNull(),
  orientation: text('orientation').notNull(),
  cameraIntrinsics: real('camera_intrinsics').array(),
  sensorWidth: integer('sensor_width'),
  sensorHeight: integer('sensor_height'),
  cameraTransform: real('camera_transform').array(),
  trackingState: text('tracking_state'),
  hasSceneDepth: boolean('has_scene_depth').notNull().default(false),
  deviceLocation: geographyPoint('device_location'),
  deviceLocationAccuracyM: real('device_location_accuracy_m'),
  createdAt: createdAt(),
});

export const aiAnalyses = pgTable('ai_analyses', {
  id: uuid('id').primaryKey(),
  scanFrameId: uuid('scan_frame_id')
    .notNull()
    .references(() => scanFrames.id, { onDelete: 'cascade' }),
  provider: text('provider').notNull(),
  model: text('model').notNull(),
  promptVersion: text('prompt_version').notNull(),
  schemaVersion: text('schema_version').notNull(),
  status: text('status').notNull(),
  sceneType: text('scene_type'),
  sceneQuality: text('scene_quality'),
  latencyMs: integer('latency_ms'),
  inputTokens: integer('input_tokens'),
  outputTokens: integer('output_tokens'),
  costEstimateMicroUsd: bigint('cost_estimate_micro_usd', { mode: 'number' }),
  rawOutputKey: text('raw_output_key'),
  errorCode: text('error_code'),
  isFixture: boolean('is_fixture').notNull().default(false),
  /** Migration 0006. */
  sceneTextFlagged: boolean('scene_text_flagged').notNull().default(false),
  createdAt: createdAt(),
});

/** `region_hint` jsonb shape (06 §4.6). */
export interface StoredRegionHint {
  evidenceFrameId: string;
  bbox: [number, number, number, number];
  source: 'model' | 'user';
}

export const observations = pgTable('observations', {
  id: uuid('id').primaryKey(),
  placeId: uuid('place_id').references(() => places.id),
  checkpointId: uuid('checkpoint_id').references(() => checkpoints.id),
  /** FK to checkpoint_connections is added by Phase 04's migration. */
  connectionId: uuid('connection_id'),
  scanId: uuid('scan_id').references(() => scans.id, { onDelete: 'set null' }),
  scanFrameId: uuid('scan_frame_id').references(() => scanFrames.id, { onDelete: 'set null' }),
  aiAnalysisId: uuid('ai_analysis_id').references(() => aiAnalyses.id, { onDelete: 'set null' }),
  featureType: text('feature_type').notNull(),
  attributes: jsonb('attributes').$type<Record<string, unknown>>().notNull().default({}),
  attributesSchemaVersion: text('attributes_schema_version').notNull(),
  origin: text('origin').notNull(),
  reviewState: text('review_state').notNull(),
  /** Publication state; exposed in the API as `publicationState` (contract D1). */
  visibility: text('visibility').notNull().default('private'),
  verificationLevel: text('verification_level').notNull().default('none'),
  regionHint: jsonb('region_hint').$type<StoredRegionHint>(),
  temporalClass: text('temporal_class').notNull(),
  observedAt: tstz('observed_at').notNull(),
  validUntil: tstz('valid_until'),
  supersededBy: uuid('superseded_by').references((): AnyPgColumn => observations.id),
  createdBy: uuid('created_by')
    .notNull()
    .references(() => users.id),
  confirmedBy: uuid('confirmed_by').references(() => users.id),
  confirmedAt: tstz('confirmed_at'),
  publishedAt: tstz('published_at'),
  hiddenReason: text('hidden_reason'),
  isFixture: boolean('is_fixture').notNull().default(false),
  /** Migration 0006: the model's feature visibility and limitation codes; null/empty for manual rows. */
  aiVisibility: text('ai_visibility'),
  aiLimitations: text('ai_limitations').array().notNull().default([]),
  updatedAt: tstz('updated_at').notNull().defaultNow(),
  createdAt: createdAt(),
});

export const spatialAnchors = pgTable('spatial_anchors', {
  id: uuid('id').primaryKey(),
  observationId: uuid('observation_id')
    .notNull()
    .references(() => observations.id, { onDelete: 'cascade' }),
  frameKind: text('frame_kind').notNull(),
  frameRef: text('frame_ref').notNull(),
  transform: real('transform').array(),
  localXyz: real('local_xyz').array(),
  position: geographyPoint('position'),
  placementMethod: text('placement_method').notNull(),
  trackingState: text('tracking_state'),
  uncertaintyM: real('uncertainty_m'),
  deviceModel: text('device_model'),
  createdAt: createdAt(),
});
