import { z } from 'zod';
import { LatLon, NullableLatLon, Timestamp, Uuid } from './common.js';
import { CheckpointStatus, CheckpointType, LocationSource, PlaceCategory, PlaceStatus } from './registry.js';

// ── GET /v1/places?bbox=minLon,minLat,maxLon,maxLat ──────────────────────────

export const BBOX_PATTERN = /^-?\d+(?:\.\d+)?,-?\d+(?:\.\d+)?,-?\d+(?:\.\d+)?,-?\d+(?:\.\d+)?$/;
export const PLACES_LIST_DEFAULT_LIMIT = 200;
export const PLACES_LIST_MAX_LIMIT = 500;

export interface Bbox {
  minLon: number;
  minLat: number;
  maxLon: number;
  maxLat: number;
}

/**
 * Parses and checks a `minLon,minLat,maxLon,maxLat` string (longitude first).
 * Returns an error message instead of throwing. Boxes crossing the antimeridian (minLon > maxLon) are rejected (06 §6.1).
 */
export function parseBbox(raw: string): { ok: true; bbox: Bbox } | { ok: false; message: string } {
  if (!BBOX_PATTERN.test(raw)) {
    return { ok: false, message: 'bbox must be "minLon,minLat,maxLon,maxLat" (decimal degrees)' };
  }
  const [minLon, minLat, maxLon, maxLat] = raw.split(',').map(Number) as [number, number, number, number];
  if ([minLon, maxLon].some((v) => v < -180 || v > 180)) return { ok: false, message: 'longitude out of range [-180, 180]' };
  if ([minLat, maxLat].some((v) => v < -90 || v > 90)) return { ok: false, message: 'latitude out of range [-90, 90]' };
  if (minLon > maxLon) return { ok: false, message: 'minLon > maxLon (antimeridian-crossing boxes are not supported)' };
  if (minLat > maxLat) return { ok: false, message: 'minLat > maxLat' };
  return { ok: true, bbox: { minLon, minLat, maxLon, maxLat } };
}

export const ListPlacesQuery = z.object({
  /** `minLon,minLat,maxLon,maxLat` in WGS84 decimal degrees — **longitude first**. */
  bbox: z
    .string()
    .regex(BBOX_PATTERN)
    .superRefine((value, ctx) => {
      const parsed = parseBbox(value);
      if (!parsed.ok) ctx.addIssue({ code: 'custom', message: parsed.message });
    }),
  category: PlaceCategory.optional(),
  limit: z.coerce.number().int().min(1).max(PLACES_LIST_MAX_LIMIT).optional(),
});
export type ListPlacesQuery = z.infer<typeof ListPlacesQuery>;

/** Evidence counts for a place; zeros until observations are published (Phase 02). */
export const PlaceEvidenceSummary = z.object({
  publishedObservations: z.number().int().min(0),
  checkpointsWithEvidence: z.number().int().min(0),
  lastObservedAt: Timestamp.nullable(),
}).meta({ id: 'PlaceEvidenceSummary' });
export type PlaceEvidenceSummary = z.infer<typeof PlaceEvidenceSummary>;

export const PlaceSummary = z.object({
  id: Uuid,
  name: z.string(),
  category: PlaceCategory,
  location: LatLon,
  evidence: PlaceEvidenceSummary,
  hasTour: z.boolean(),
  /** True for seeded demo fixtures (e.g. FX-01). Clients must label these "Demo fixture". */
  isFixture: z.boolean(),
}).meta({ id: 'PlaceSummary' });
export type PlaceSummary = z.infer<typeof PlaceSummary>;

export const PlaceList = z.object({
  items: z.array(PlaceSummary),
  /** True when more places matched than `limit`; zoom in or cluster on the client. */
  truncated: z.boolean(),
}).meta({ id: 'PlaceList' });
export type PlaceList = z.infer<typeof PlaceList>;

// ── GET /v1/places/{placeId} (minimal detail, v0) ─────────────────────────────

export const PlaceIdParams = z.object({
  placeId: Uuid,
});
export type PlaceIdParams = z.infer<typeof PlaceIdParams>;

export const PlaceLocation = LatLon.extend({
  accuracyM: z.number().min(0).nullable(),
  source: LocationSource,
}).meta({ id: 'PlaceLocation' });
export type PlaceLocation = z.infer<typeof PlaceLocation>;

export const PlaceFloor = z.object({
  id: Uuid,
  /** 0 = level of the main entrance; negative = below. */
  levelIndex: z.number().int(),
  label: z.string(),
}).meta({ id: 'PlaceFloor' });
export type PlaceFloor = z.infer<typeof PlaceFloor>;

export const Checkpoint = z.object({
  id: Uuid,
  placeId: Uuid,
  type: CheckpointType,
  name: z.string(),
  floorId: Uuid.nullable(),
  isPrimaryEntrance: z.boolean(),
  onMainRoute: z.boolean(),
  /** Outdoor/entrance points only; `null` indoors. */
  location: NullableLatLon,
  locationAccuracyM: z.number().min(0).nullable(),
  status: CheckpointStatus,
  isFixture: z.boolean(),
}).meta({ id: 'Checkpoint' });
export type Checkpoint = z.infer<typeof Checkpoint>;

export const PlaceDetail = z.object({
  id: Uuid,
  name: z.string(),
  category: PlaceCategory,
  location: PlaceLocation,
  addressText: z.string().nullable(),
  status: PlaceStatus,
  floors: z.array(PlaceFloor),
  checkpoints: z.array(Checkpoint),
  evidence: PlaceEvidenceSummary,
  hasTour: z.boolean(),
  lastUpdatedAt: Timestamp,
  isFixture: z.boolean(),
}).meta({ id: 'PlaceDetail' });
export type PlaceDetail = z.infer<typeof PlaceDetail>;
