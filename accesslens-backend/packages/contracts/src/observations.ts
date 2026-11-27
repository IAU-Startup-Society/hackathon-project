/**
 * Observations and spatial anchors (06 §4.5–4.6) — Phase 02, additive to contract v0.
 * Enum registries shared with the database CHECK constraints (migration 0004_p02_lens).
 */
import { z } from 'zod';

/** `observations.attributes_schema_version` for attributes validated by FeatureAttributes (07 §5.2). */
export const OBSERVATION_ATTRIBUTES_SCHEMA_VERSION = '1.0';

export const SPATIAL_FRAME_KINDS = ['ar_session', 'ar_world_map', 'venue_local', 'wgs84'] as const;
export const SpatialFrameKind = z.enum(SPATIAL_FRAME_KINDS).meta({ id: 'SpatialFrameKind' });
export type SpatialFrameKind = z.infer<typeof SpatialFrameKind>;

export const PLACEMENT_METHODS = ['auto_depth', 'auto_raycast', 'user_tap', 'map_pin'] as const;
export const PlacementMethod = z.enum(PLACEMENT_METHODS).meta({ id: 'PlacementMethod' });
export type PlacementMethod = z.infer<typeof PlacementMethod>;
