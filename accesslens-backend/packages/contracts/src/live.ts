/**
 * Live Lens semantic analysis — AccessLens Live 2.0 (docs/live-2/04-model-and-api-contracts.md).
 *
 * `POST /v1/live/frames` is **stateless**: the frame is analysed and dropped (no media asset, no scan,
 * no observation row, no image in logs). Live results are ephemeral hints for the camera overlay; saving
 * something to a place still goes through the reviewed scan flow (`analyzeFrame` → review → publish).
 *
 * Coordinates: every box is `[x0, y0, x1, y1]` in 0…1 of the uploaded upright image, origin top-left
 * (same convention as `RegionHint`). Gemini's `box_2d` `[ymin, xmin, ymax, xmax]` on 0–1000 is mapped
 * server-side. The model returns enumerated codes only — no free text reaches the app.
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';
import { AnalysisProvider, Limitation, SceneQuality } from './registry.js';

export const LIVE_SCHEMA_VERSION = 'live-2';
/** Live prompt in use (`live-2026.11-2` since AccessLens 3.0 path first; v1 kept frozen for comparison). */
export const LIVE_PROMPT_VERSION = 'live-2026.11-2';
/** Live frames are small: long edge ≤ 1024 px, ≤ 400 kB. */
export const LIVE_FRAME_MAX_BYTES = 400_000;
export const LIVE_FRAME_MAX_LONG_EDGE_PX = 1024;
/** A live result older than this is useless to the camera overlay; the server gives up earlier than for keyframes. */
export const LIVE_DEADLINE_MS = 9_000;
export const LIVE_MAX_LOCAL_DETECTIONS = 20;
export const LIVE_MAX_OBSERVATIONS = 30;
/** Multipart part names for `POST /v1/live/frames`. */
export const LIVE_IMAGE_PART = 'image';
export const LIVE_META_PART = 'meta';

/** What an object is. `unknown_object` = something physical whose category is unclear (still reported). */
export const LIVE_CATEGORIES = [
  // temporary / movable
  'chair', 'table', 'sofa', 'bench', 'bag', 'luggage', 'box', 'cart', 'bin', 'bicycle', 'scooter', 'plant_pot',
  'sign_board', 'cone_or_barrier', 'cable', 'clothing_rack', 'person',
  // structural / environment
  'stairs', 'step', 'threshold', 'curb', 'ramp', 'door', 'elevator', 'handrail', 'column', 'narrow_passage',
  'uneven_surface', 'wet_surface', 'level_change',
  // fallback
  'other_object', 'unknown_object',
] as const;
export const LiveCategory = z.enum(LIVE_CATEGORIES).meta({ id: 'LiveCategory' });
export type LiveCategory = z.infer<typeof LiveCategory>;

/** Permanence: structural features stay; temporary objects can move; people always move. */
export const LIVE_KINDS = ['structural', 'temporary_object', 'person', 'unknown'] as const;
export const LiveKind = z.enum(LIVE_KINDS).meta({ id: 'LiveKind' });
export type LiveKind = z.infer<typeof LiveKind>;

/** Where the object is relative to the visible walkway — the model's visual impression, never a measurement. */
export const LIVE_PATH_RELATIONS = ['in_walkway', 'at_walkway_edge', 'away_from_walkway', 'unclear'] as const;
export const LivePathRelation = z.enum(LIVE_PATH_RELATIONS).meta({ id: 'LivePathRelation' });

/** Possible accessibility impact (coded; the app writes the words). */
export const LIVE_IMPACTS = [
  'may_block_passage', 'may_narrow_passage', 'level_change', 'trip_hazard', 'surface_issue',
  'positive_access_feature', 'none_apparent', 'unclear',
] as const;
export const LiveImpact = z.enum(LIVE_IMPACTS).meta({ id: 'LiveImpact' });

export const LIVE_VISIBILITIES = ['observed', 'partially_observed', 'uncertain'] as const;
export const LiveVisibility = z.enum(LIVE_VISIBILITIES).meta({ id: 'LiveVisibility' });

/** Mobility context sent as codes (never free text): what the person's profile cares about. */
export const LIVE_NEEDS = [
  'step_free_required', 'wide_clearance_required', 'handrail_preferred', 'stable_ground_preferred',
  'rest_points_preferred',
] as const;
export const LiveNeed = z.enum(LIVE_NEEDS).meta({ id: 'LiveNeed' });

const Box = z.array(z.number().min(0).max(1)).length(4);

/** A detection made on the phone, offered to the model as evidence (it may be wrong). */
export const LiveLocalDetection = z.object({
  /** Session-local track id, e.g. `t12`. */
  trackRef: z.string().regex(/^[A-Za-z0-9_-]{1,24}$/),
  /** On-device class name (DETR/COCO-panoptic label or `unknown`). */
  localLabel: z.string().regex(/^[a-z0-9 ()_-]{1,32}$/),
  box: Box,
  /** True if the phone's geometry put it inside the estimated movement corridor. */
  inEstimatedPath: z.boolean().optional(),
}).meta({ id: 'LiveLocalDetection' });
export type LiveLocalDetection = z.infer<typeof LiveLocalDetection>;

export const LiveFrameMeta = z.object({
  /** Client frame id; echoed back so stale or out-of-order answers can be dropped. */
  frameId: Uuid,
  capturedAt: Timestamp,
  imageWidth: z.number().int().min(1).max(LIVE_FRAME_MAX_LONG_EDGE_PX),
  imageHeight: z.number().int().min(1).max(LIVE_FRAME_MAX_LONG_EDGE_PX),
  needs: z.array(LiveNeed).max(LIVE_NEEDS.length).optional(),
  localDetections: z.array(LiveLocalDetection).max(LIVE_MAX_LOCAL_DETECTIONS).optional(),
}).meta({ id: 'LiveFrameMeta' });
export type LiveFrameMeta = z.infer<typeof LiveFrameMeta>;

export const LiveObservation = z.object({
  /** One of the supplied `localDetections[].trackRef`, or null (the server drops refs it did not send). */
  trackRef: z.string().nullable(),
  category: LiveCategory,
  kind: LiveKind,
  visibility: LiveVisibility,
  /** `[x0, y0, x1, y1]` normalised, top-left origin; null when the extent is not clear. */
  box: Box.nullable(),
  pathRelation: LivePathRelation,
  impact: LiveImpact,
  uncertainty: z.array(Limitation).max(6),
  /** Always true (set by the server): a live observation is unverified until a person reviews it. */
  verificationRequired: z.boolean(),
}).meta({ id: 'LiveObservation' });
export type LiveObservation = z.infer<typeof LiveObservation>;

export const LIVE_NOTICES = [
  'ABSENCE_NOT_DETERMINABLE', 'NO_MEASUREMENTS', 'SCENE_TEXT_IGNORED', 'ANALYSIS_DECLINED',
] as const;
export const LiveNotice = z.enum(LIVE_NOTICES).meta({ id: 'LiveNotice' });
export type LiveNotice = z.infer<typeof LiveNotice>;

export const LiveAnalysisResponse = z.object({
  schemaVersion: z.literal(LIVE_SCHEMA_VERSION),
  frameId: Uuid,
  provider: AnalysisProvider,
  model: z.string(),
  promptVersion: z.string(),
  isFixture: z.boolean(),
  latencyMs: z.number().int().min(0),
  sceneQuality: SceneQuality,
  observations: z.array(LiveObservation).max(LIVE_MAX_OBSERVATIONS),
  notices: z.array(LiveNotice),
}).meta({ id: 'LiveAnalysisResponse' });
export type LiveAnalysisResponse = z.infer<typeof LiveAnalysisResponse>;
