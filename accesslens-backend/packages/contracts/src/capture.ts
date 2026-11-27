/**
 * AccessCapture write endpoints (07 §4.3, §4.5) — Phase 04, additive to contract v0:
 * create a place (contributor), create checkpoints, create checkpoint connections.
 * A connection only says that two checkpoints are linked and how (`mode`); whether it is usable
 * for someone comes only from observations on it (06 §4.3).
 */
import { z } from 'zod';
import { LatLon, Timestamp, Uuid } from './common.js';
import { Checkpoint } from './places.js';
import { CHECKPOINT_TYPES, CONNECTION_MODES, PlaceCategory } from './registry.js';

export const ConnectionMode = z.enum(CONNECTION_MODES).meta({ id: 'ConnectionMode' });
export type ConnectionMode = z.infer<typeof ConnectionMode>;

/** Floors referenced by checkpoints: 0 = main entrance level, negative = below (06 §4.2). */
export const FLOOR_LEVEL_MIN = -10;
export const FLOOR_LEVEL_MAX = 200;

// ── Checkpoints ──────────────────────────────────────────────────────────────

export const CheckpointList = z.object({
  items: z.array(Checkpoint),
}).meta({ id: 'CheckpointList' });
export type CheckpointList = z.infer<typeof CheckpointList>;

export const CreateCheckpointRequest = z.object({
  type: z.enum(CHECKPOINT_TYPES),
  name: z.string().trim().min(1).max(200),
  /** Creates the floor when the place does not have it yet (label = `floorLabel` or the number). */
  floorLevelIndex: z.number().int().min(FLOOR_LEVEL_MIN).max(FLOOR_LEVEL_MAX).nullable().optional(),
  floorLabel: z.string().trim().min(1).max(100).optional(),
  /** Only for `type = entrance`; at most one per place. */
  isPrimaryEntrance: z.boolean().optional(),
  onMainRoute: z.boolean().optional(),
  /** Outdoor/entrance points only. */
  location: LatLon.extend({ accuracyM: z.number().min(0).max(10_000).optional() }).optional(),
}).meta({ id: 'CreateCheckpointRequest' });
export type CreateCheckpointRequest = z.infer<typeof CreateCheckpointRequest>;

// ── Connections ──────────────────────────────────────────────────────────────

export const CheckpointConnection = z.object({
  id: Uuid,
  placeId: Uuid,
  fromCheckpointId: Uuid,
  toCheckpointId: Uuid,
  mode: ConnectionMode,
  isBidirectional: z.boolean(),
  note: z.string().nullable(),
  /** Recorded length in metres (indoor platform, migration 0008); absent/`null` = not recorded. */
  lengthM: z.number().positive().nullable().optional(),
  /** How the length was obtained (`CONNECTION_LENGTH_METHODS` in indoor.ts). */
  lengthMethod: z.enum(['tape_measure', 'laser_measure', 'measuring_wheel', 'paced_estimate']).nullable().optional(),
}).meta({ id: 'CheckpointConnection' });
export type CheckpointConnection = z.infer<typeof CheckpointConnection>;

export const CheckpointConnectionList = z.object({
  items: z.array(CheckpointConnection),
}).meta({ id: 'CheckpointConnectionList' });
export type CheckpointConnectionList = z.infer<typeof CheckpointConnectionList>;

export const CreateConnectionRequest = z.object({
  fromCheckpointId: Uuid,
  toCheckpointId: Uuid,
  mode: ConnectionMode,
  isBidirectional: z.boolean().optional(),
  note: z.string().trim().min(1).max(500).optional(),
  /** Optional measured or paced length in metres; give both or neither. Never estimated from images. */
  lengthM: z.number().positive().max(5000).optional(),
  lengthMethod: z.enum(['tape_measure', 'laser_measure', 'measuring_wheel', 'paced_estimate']).optional(),
}).meta({ id: 'CreateConnectionRequest' });
export type CreateConnectionRequest = z.infer<typeof CreateConnectionRequest>;

// ── Places (POST /v1/places) ─────────────────────────────────────────────────

/** Where a contributor-created place's pin came from. */
export const CREATE_PLACE_LOCATION_SOURCES = ['gps_capture', 'map_pin', 'manual'] as const;

/** Possible duplicates are places within this distance (06 §6.1). */
export const DUPLICATE_RADIUS_M = 75;

export const CreatePlaceRequest = z.object({
  name: z.string().trim().min(1).max(200),
  category: PlaceCategory,
  location: LatLon.extend({
    accuracyM: z.number().min(0).max(10_000).optional(),
    source: z.enum(CREATE_PLACE_LOCATION_SOURCES),
  }),
  addressText: z.string().trim().min(1).max(500).optional(),
  /** Apple Maps place ID stored only as a reference; name and pin are set by the contributor. */
  externalRef: z.object({ provider: z.literal('apple_maps'), id: z.string().trim().min(1).max(200) }).optional(),
  /** Create even if `possible_duplicate` would be returned (after the contributor has seen the candidates). */
  confirmNotDuplicate: z.boolean().optional(),
}).meta({ id: 'CreatePlaceRequest' });
export type CreatePlaceRequest = z.infer<typeof CreatePlaceRequest>;

/** Candidate in a `409 possible_duplicate` problem body (`candidates[]`). */
export const DuplicateCandidate = z.object({
  id: Uuid,
  name: z.string(),
  category: PlaceCategory,
  location: LatLon,
  distanceM: z.number().min(0),
}).meta({ id: 'DuplicateCandidate' });
export type DuplicateCandidate = z.infer<typeof DuplicateCandidate>;


// ── Presigned media uploads (07 §4.8, 09 §6.5) ───────────────────────────────

/** Kinds uploaded through the presigned flow (tour photos and panoramas). */
export const UPLOAD_MEDIA_KINDS = ['photo', 'panorama_equirect'] as const;
/** Accepted upload types; checked again by magic bytes. HEIC is not accepted (ADR-010). */
export const UPLOAD_MIME_TYPES = ['image/jpeg', 'image/png'] as const;
/** 09 §6.5: photo ≤ 10 MB, panorama ≤ 25 MB. */
export const UPLOAD_MAX_BYTES: Record<(typeof UPLOAD_MEDIA_KINDS)[number], number> = {
  photo: 10_000_000,
  panorama_equirect: 25_000_000,
};

export const CreateUploadRequest = z.object({
  kind: z.enum(UPLOAD_MEDIA_KINDS),
  mimeType: z.enum(UPLOAD_MIME_TYPES),
  byteSize: z.number().int().min(1).max(25_000_000),
  /** Hex SHA-256 of the exact bytes that will be PUT. */
  sha256: z.string().regex(/^[0-9a-f]{64}$/),
  placeId: Uuid.optional(),
}).meta({ id: 'CreateUploadRequest' });
export type CreateUploadRequest = z.infer<typeof CreateUploadRequest>;

export const UploadCreated = z.object({
  mediaId: Uuid,
  upload: z.object({
    method: z.literal('PUT'),
    /**
     * Opaque pre-signed URL, valid 10 minutes, bound to the declared size and type. May be relative to
     * the API base URL (local storage) or absolute (object storage). Send no Authorization header.
     */
    url: z.string().min(1),
    headers: z.record(z.string(), z.string()),
    expiresAt: Timestamp,
  }),
}).meta({ id: 'UploadCreated' });
export type UploadCreated = z.infer<typeof UploadCreated>;

export const UPLOAD_REJECTION_REASONS = [
  'size_mismatch',
  'checksum_mismatch',
  'unsupported_type',
  'too_many_pixels',
  'undecodable',
  'panorama_not_2_to_1',
] as const;

export const UploadCompleted = z.object({
  mediaId: Uuid,
  /** `ready`: re-encoded without metadata, display + thumbnail stored. `rejected`: final; upload again. */
  status: z.enum(['ready', 'rejected']),
  width: z.number().int().min(1).nullable(),
  height: z.number().int().min(1).nullable(),
  rejectionReason: z.enum(UPLOAD_REJECTION_REASONS).nullable(),
}).meta({ id: 'UploadCompleted' });
export type UploadCompleted = z.infer<typeof UploadCompleted>;

export const MediaIdParams = z.object({ mediaId: Uuid });
export type MediaIdParams = z.infer<typeof MediaIdParams>;
