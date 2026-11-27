/**
 * Enum registries shared by the API, the database CHECK constraints and the iOS client.
 * Values are lower_snake_case (07 §2) except analysis notices, which are UPPER_SNAKE_CASE codes (07 §4.6).
 * Sources: 06 §4 (tables) and 07 §5.2–§5.3 (feature registry, canonical analysis schema).
 * Adding a value is an additive change; removing or renaming one is breaking.
 */
import { z } from 'zod';

// ── Identity (06 §4.1) ────────────────────────────────────────────────────────
export const USER_KINDS = ['guest', 'registered'] as const;
export const UserKind = z.enum(USER_KINDS).meta({ id: 'UserKind' });
export type UserKind = z.infer<typeof UserKind>;

export const USER_ROLES = ['viewer', 'contributor', 'verifier', 'moderator', 'admin'] as const;
export const UserRole = z.enum(USER_ROLES).meta({ id: 'UserRole' });
export type UserRole = z.infer<typeof UserRole>;

export const AUTH_PROVIDERS = ['guest', 'invite', 'apple'] as const;
export const INVITE_ROLES_GRANTED = ['contributor', 'verifier'] as const;

// ── Places (06 §4.2) ──────────────────────────────────────────────────────────
export const PLACE_CATEGORIES = [
  'education',
  'government',
  'health',
  'culture',
  'food_drink',
  'retail',
  'transport_hub',
  'park',
  'sports',
  'religious',
  'office',
  'accommodation',
  'other',
] as const;
export const PlaceCategory = z.enum(PLACE_CATEGORIES).meta({ id: 'PlaceCategory' });
export type PlaceCategory = z.infer<typeof PlaceCategory>;

export const PLACE_STATUSES = ['active', 'merged', 'archived', 'hidden'] as const;
export const PlaceStatus = z.enum(PLACE_STATUSES).meta({ id: 'PlaceStatus' });
export type PlaceStatus = z.infer<typeof PlaceStatus>;

export const LOCATION_SOURCES = ['gps_capture', 'map_pin', 'osm_import', 'manual'] as const;
export const LocationSource = z.enum(LOCATION_SOURCES).meta({ id: 'LocationSource' });
export type LocationSource = z.infer<typeof LocationSource>;

export const EXTERNAL_REF_PROVIDERS = ['apple_maps', 'osm'] as const;

// ── Checkpoints (06 §4.3) ─────────────────────────────────────────────────────
export const CHECKPOINT_TYPES = [
  'entrance',
  'lobby',
  'corridor',
  'elevator',
  'stairs',
  'ramp',
  'restroom',
  'room',
  'seating_area',
  'parking',
  'outdoor_path',
  'other',
] as const;
export const CheckpointType = z.enum(CHECKPOINT_TYPES).meta({ id: 'CheckpointType' });
export type CheckpointType = z.infer<typeof CheckpointType>;

export const CHECKPOINT_STATUSES = ['active', 'archived'] as const;
export const CheckpointStatus = z.enum(CHECKPOINT_STATUSES).meta({ id: 'CheckpointStatus' });
export type CheckpointStatus = z.infer<typeof CheckpointStatus>;

export const CONNECTION_MODES = [
  'walkway',
  'door',
  'ramp',
  'stairs',
  'elevator',
  'platform_lift',
  'escalator',
  'unknown',
] as const;

// ── Scans and frames (06 §4.4) ────────────────────────────────────────────────
export const DEVICE_TIERS = ['lidar', 'ar', 'photo_only'] as const;
export const DeviceTier = z.enum(DEVICE_TIERS).meta({ id: 'DeviceTier' });
export type DeviceTier = z.infer<typeof DeviceTier>;

export const SCAN_STATUSES = ['open', 'submitted', 'published', 'abandoned'] as const;

export const FRAME_ORIENTATIONS = ['up', 'right', 'down', 'left'] as const;
export const FrameOrientation = z.enum(FRAME_ORIENTATIONS).meta({ id: 'FrameOrientation' });
export type FrameOrientation = z.infer<typeof FrameOrientation>;

export const TRACKING_STATES = [
  'normal',
  'limited_initializing',
  'limited_excessive_motion',
  'limited_insufficient_features',
  'limited_relocalizing',
  'not_available',
] as const;
export const TrackingState = z.enum(TRACKING_STATES).meta({ id: 'TrackingState' });
export type TrackingState = z.infer<typeof TrackingState>;

// ── AI analyses (06 §4.4, 07 §5) ──────────────────────────────────────────────
export const ANALYSIS_PROVIDERS = ['gemini', 'openai', 'anthropic', 'fixture'] as const;
export const AnalysisProvider = z.enum(ANALYSIS_PROVIDERS).meta({ id: 'AnalysisProvider' });
export type AnalysisProvider = z.infer<typeof AnalysisProvider>;

export const ANALYSIS_STATUSES = [
  'succeeded',
  'invalid_output',
  'provider_error',
  'timeout',
  'rejected_input',
  'budget_exceeded',
] as const;
export const AnalysisStatus = z.enum(ANALYSIS_STATUSES).meta({ id: 'AnalysisStatus' });
export type AnalysisStatus = z.infer<typeof AnalysisStatus>;

export const SCENE_TYPES = [
  'building_entrance',
  'corridor',
  'room',
  'restroom',
  'elevator_area',
  'stairwell',
  'outdoor_path',
  'street_crossing',
  'parking',
  'other',
  'not_relevant',
] as const;
export const SceneType = z.enum(SCENE_TYPES).meta({ id: 'SceneType' });
export type SceneType = z.infer<typeof SceneType>;

export const SCENE_QUALITIES = ['good', 'dark', 'blurry', 'obstructed', 'not_relevant'] as const;
export const SceneQuality = z.enum(SCENE_QUALITIES).meta({ id: 'SceneQuality' });
export type SceneQuality = z.infer<typeof SceneQuality>;

/** Every feature type in the registry (07 §5.2), including manual-only ones. */
export const FEATURE_TYPES = [
  'entrance',
  'stairs',
  'step',
  'threshold',
  'ramp',
  'curb_ramp',
  'raised_curb',
  'door',
  'handrail',
  'elevator',
  'platform_lift',
  'escalator',
  'passage',
  'passage_narrowing',
  'surface',
  'obstruction',
  'seating',
  'accessible_restroom',
  'accessible_parking',
  'route_check',
  'place_survey',
] as const;
export const FeatureType = z.enum(FEATURE_TYPES).meta({ id: 'FeatureType' });
export type FeatureType = z.infer<typeof FeatureType>;

/** Feature types the model may suggest (canonical schema 07 §5.3). */
export const AI_FEATURE_TYPES = [
  'entrance',
  'stairs',
  'step',
  'threshold',
  'ramp',
  'curb_ramp',
  'raised_curb',
  'door',
  'handrail',
  'elevator',
  'platform_lift',
  'escalator',
  'passage_narrowing',
  'surface',
  'obstruction',
  'seating',
  'accessible_restroom',
  'accessible_parking',
] as const;
export const AiFeatureType = z.enum(AI_FEATURE_TYPES);
export type AiFeatureType = z.infer<typeof AiFeatureType>;

/** Checklist used by the server to compute `notSeenInFrame` (07 §5.5 step 5). */
export const NOT_SEEN_CHECKLIST = [
  'stairs',
  'step',
  'ramp',
  'door',
  'handrail',
  'elevator',
  'obstruction',
  'seating',
] as const satisfies readonly AiFeatureType[];

export const FEATURE_VISIBILITIES = ['clearly_visible', 'partially_visible', 'uncertain'] as const;
export const FeatureVisibility = z.enum(FEATURE_VISIBILITIES).meta({ id: 'FeatureVisibility' });
export type FeatureVisibility = z.infer<typeof FeatureVisibility>;

export const LIMITATIONS = [
  'partially_out_of_frame',
  'occluded',
  'low_light',
  'glare_or_reflection',
  'perspective_distortion',
  'scale_not_determinable',
  'far_away',
] as const;
export const Limitation = z.enum(LIMITATIONS).meta({ id: 'Limitation' });
export type Limitation = z.infer<typeof Limitation>;

export const HANDRAIL_PRESENCE = ['present', 'absent', 'not_visible'] as const;
export const HandrailPresence = z.enum(HANDRAIL_PRESENCE);
export const HANDRAIL_SIDES = ['left', 'right', 'both', 'unclear'] as const;
export const HandrailSides = z.enum(HANDRAIL_SIDES);
export const DOOR_OPERATIONS = [
  'automatic_sliding',
  'automatic_swing',
  'powered_button',
  'manual_swing',
  'manual_sliding',
  'revolving',
  'unclear',
] as const;
export const DoorOperation = z.enum(DOOR_OPERATIONS);
export const SURFACE_CONDITIONS = ['firm_even', 'uneven', 'loose', 'damaged', 'wet', 'unclear'] as const;
export const SurfaceCondition = z.enum(SURFACE_CONDITIONS);
export const OBSTRUCTION_KINDS = ['bin', 'furniture', 'vehicle', 'construction', 'goods', 'other'] as const;
export const ObstructionKind = z.enum(OBSTRUCTION_KINDS);
export const BLOCKS_PASSAGE = ['fully', 'partially', 'unclear'] as const;
export const BlocksPassage = z.enum(BLOCKS_PASSAGE);

export const ANALYSIS_NOTICES = [
  'ABSENCE_NOT_DETERMINABLE',
  'AI_SUGGESTIONS_NEED_CONFIRMATION',
  'ANALYSIS_DECLINED',
  'SCENE_TEXT_IGNORED',
] as const;
export const AnalysisNotice = z.enum(ANALYSIS_NOTICES).meta({ id: 'AnalysisNotice' });
export type AnalysisNotice = z.infer<typeof AnalysisNotice>;

// ── Observations (06 §4.6) ────────────────────────────────────────────────────
export const OBSERVATION_ORIGINS = ['ai_suggested', 'manual', 'venue_declared', 'imported'] as const;
export const ObservationOrigin = z.enum(OBSERVATION_ORIGINS).meta({ id: 'ObservationOrigin' });
export type ObservationOrigin = z.infer<typeof ObservationOrigin>;

export const REVIEW_STATES = ['suggested', 'confirmed', 'corrected', 'rejected'] as const;
export const ReviewState = z.enum(REVIEW_STATES).meta({ id: 'ReviewState' });
export type ReviewState = z.infer<typeof ReviewState>;

/** DB column `observations.visibility`; exposed in the API as `publicationState` (see README, deviation D1). */
export const PUBLICATION_STATES = ['private', 'published', 'hidden'] as const;
export const PublicationState = z.enum(PUBLICATION_STATES).meta({ id: 'PublicationState' });
export type PublicationState = z.infer<typeof PublicationState>;

export const VERIFICATION_LEVELS = [
  'none',
  'contributor_confirmed',
  'community_corroborated',
  'professionally_verified',
] as const;

export const TEMPORAL_CLASSES = ['structural', 'operational', 'temporary', 'route_check'] as const;

// ── Errors (07 §6) ────────────────────────────────────────────────────────────
export const PROBLEM_CODES = [
  'validation_failed',
  'unauthorized',
  'forbidden',
  'not_found',
  'conflict',
  'stale_state',
  'possible_duplicate',
  'analysis_in_progress',
  'payload_too_large',
  'unsupported_media_type',
  'rate_limited',
  'analysis_invalid_output',
  'analysis_provider_unavailable',
  'analysis_budget_exceeded',
  'analysis_timeout',
  'internal_error',
] as const;
export type ProblemCode = (typeof PROBLEM_CODES)[number];

/** HTTP status and retryability per problem code (07 §6). */
export const PROBLEM_CODE_INFO: Record<ProblemCode, { status: number; retryable: boolean; title: string }> = {
  validation_failed: { status: 400, retryable: false, title: 'Request validation failed' },
  unauthorized: { status: 401, retryable: false, title: 'Authentication required' },
  forbidden: { status: 403, retryable: false, title: 'Not allowed' },
  not_found: { status: 404, retryable: false, title: 'Not found' },
  conflict: { status: 409, retryable: false, title: 'Conflict' },
  stale_state: { status: 409, retryable: false, title: 'State changed' },
  possible_duplicate: { status: 409, retryable: false, title: 'A similar place exists nearby' },
  analysis_in_progress: { status: 409, retryable: true, title: 'Another analysis is in progress' },
  payload_too_large: { status: 413, retryable: false, title: 'Payload too large' },
  unsupported_media_type: { status: 415, retryable: false, title: 'Unsupported media type' },
  rate_limited: { status: 429, retryable: true, title: 'Too many requests' },
  analysis_invalid_output: { status: 502, retryable: true, title: 'Analysis output could not be read' },
  analysis_provider_unavailable: { status: 503, retryable: true, title: 'Analysis service unavailable' },
  analysis_budget_exceeded: { status: 503, retryable: false, title: 'Analysis budget reached' },
  analysis_timeout: { status: 504, retryable: true, title: 'Analysis took too long' },
  internal_error: { status: 500, retryable: true, title: 'Internal error' },
};
