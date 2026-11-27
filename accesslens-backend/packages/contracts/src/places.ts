import { z } from 'zod';
import { LatLon, NullableLatLon, Timestamp, Uuid } from './common.js';
import { CheckpointStatus, CheckpointType, LocationSource, PlaceCategory, PlaceStatus } from './registry.js';
import { NeedsProfile, NoteCode, SuitabilitySummary } from './suitability.js';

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

/**
 * A general (non-personal) fact for "What's here" (04 §5.4): what eligible evidence says, with tier and date.
 * Added in Phase 03. `state = stale` means only out-of-window evidence exists ("may have changed").
 */
export const PlaceFact = z.object({
  /** `null` = place level. */
  checkpointId: Uuid.nullable(),
  /** e.g. `steps.count`, `door.clear_width_cm`, `elevator.status` (08 §6.3). */
  key: z.string(),
  featureType: z.string(),
  state: z.enum(['known', 'conflicting', 'stale']),
  value: z.union([z.string(), z.number(), z.boolean()]).nullable(),
  unit: z.enum(['cm', 'percent', 'count']).nullable(),
  /** ± in `unit`, for measurements. */
  uncertainty: z.number().min(0).nullable(),
  /** 4 professionally verified · 3 community corroborated · 2 contributor confirmed or venue declared. */
  tier: z.number().int().min(0).max(4).nullable(),
  lastObservedAt: Timestamp.nullable(),
  observationIds: z.array(Uuid),
  notes: z.array(NoteCode),
}).meta({ id: 'PlaceFact' });
export type PlaceFact = z.infer<typeof PlaceFact>;

/** Provenance counts (04 §5.4 item 8). */
export const PlaceSources = z.object({
  communityObservations: z.number().int().min(0),
  venueDeclaredObservations: z.number().int().min(0),
  /** True when the facts come from a labelled demo fixture, not from published observations. */
  fromFixture: z.boolean(),
}).meta({ id: 'PlaceSources' });
export type PlaceSources = z.infer<typeof PlaceSources>;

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
  /**
   * Phase 03 (optional so v0 clients and recordings stay valid; the API always sends them):
   * general facts, never personalised — personal results come from evaluateSuitability.
   */
  facts: z.array(PlaceFact).optional(),
  sources: PlaceSources.optional(),
  /** The time the facts were resolved at (freshness windows are relative to it). */
  factsAsOf: Timestamp.optional(),
}).meta({ id: 'PlaceDetail' });
export type PlaceDetail = z.infer<typeof PlaceDetail>;

// ── POST /v1/places/query — viewport with personal suitability (07 §4.3) ─────

export const BboxObject = z.object({
  minLon: z.number().min(-180).max(180),
  minLat: z.number().min(-90).max(90),
  maxLon: z.number().min(-180).max(180),
  maxLat: z.number().min(-90).max(90),
}).meta({ id: 'BboxObject' });

export const QueryPlacesRequest = z
  .object({
    area: z.object({ bbox: BboxObject }).strict(),
    categories: z.array(PlaceCategory).max(20).optional(),
    /** Sent only to compute results; never stored or logged (ADR-014). */
    profile: NeedsProfile,
    asOf: Timestamp.optional(),
    limit: z.number().int().min(1).max(PLACES_LIST_MAX_LIMIT).optional(),
  })
  .strict()
  .superRefine((v, ctx) => {
    const b = v.area.bbox;
    if (b.minLon > b.maxLon) ctx.addIssue({ code: 'custom', path: ['area', 'bbox'], message: 'minLon > maxLon (antimeridian-crossing boxes are not supported)' });
    if (b.minLat > b.maxLat) ctx.addIssue({ code: 'custom', path: ['area', 'bbox'], message: 'minLat > maxLat' });
  })
  .meta({ id: 'QueryPlacesRequest' });
export type QueryPlacesRequest = z.infer<typeof QueryPlacesRequest>;

export const PersonalPlaceSummary = PlaceSummary.extend({
  suitability: SuitabilitySummary,
}).meta({ id: 'PersonalPlaceSummary' });
export type PersonalPlaceSummary = z.infer<typeof PersonalPlaceSummary>;

export const QueryPlacesResponse = z.object({
  items: z.array(PersonalPlaceSummary),
  truncated: z.boolean(),
  asOf: Timestamp,
  engineVersion: z.string(),
  catalogVersion: z.string(),
}).meta({ id: 'QueryPlacesResponse' });
export type QueryPlacesResponse = z.infer<typeof QueryPlacesResponse>;

// ── GET /v1/places/search?q=&near=lat,lon&limit= (07 §4.3) ──────────────────

export const NEAR_PATTERN = /^-?\d+(?:\.\d+)?,-?\d+(?:\.\d+)?$/;
export const PLACES_SEARCH_MAX_LIMIT = 50;

export const SearchPlacesQuery = z.object({
  q: z.string().trim().min(1).max(100),
  /** `lat,lon` (latitude first, like the coordinate objects) to bias results by distance. */
  near: z
    .string()
    .regex(NEAR_PATTERN)
    .superRefine((value, ctx) => {
      const [lat, lon] = value.split(',').map(Number) as [number, number];
      if (lat < -90 || lat > 90 || lon < -180 || lon > 180) ctx.addIssue({ code: 'custom', message: 'near out of range' });
    })
    .optional(),
  limit: z.coerce.number().int().min(1).max(PLACES_SEARCH_MAX_LIMIT).optional(),
});
export type SearchPlacesQuery = z.infer<typeof SearchPlacesQuery>;
