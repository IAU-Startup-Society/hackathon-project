/**
 * AccessView tours (06 §4.8, 07 §4.9, 09 §6) — Phase 04, additive to contract v0.
 * One node-graph model for every tour type (ADR-008): tours → nodes → links + hotspots → observations.
 * A tour link only says "the photographer went from here to there"; it is NEVER traversability
 * evidence (09 §6.4). Every tour carries its `kind`; clients always show the matching label
 * ("Photo walkthrough" / "360° tour").
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';
import { ObservationAttributes } from './observations.js';
import {
  CHECKPOINT_TYPES,
  CONNECTION_MODES,
  FeatureType,
  PUBLICATION_STATES,
  VERIFICATION_LEVELS,
} from './registry.js';

// ── Registries (shared with the CHECK constraints of migration 0005_p04_tours) ──

export const TOUR_KINDS = ['photo_walkthrough', 'panorama_360', 'mesh_3d'] as const;
export const TourKind = z.enum(TOUR_KINDS).meta({ id: 'TourKind' });
export type TourKind = z.infer<typeof TourKind>;

/** Kinds that can be authored through the API today (`mesh_3d` is Phase 07). */
export const AUTHORABLE_TOUR_KINDS = ['photo_walkthrough', 'panorama_360'] as const;

export const TOUR_STATUSES = ['draft', 'published', 'archived'] as const;
export const TourStatus = z.enum(TOUR_STATUSES).meta({ id: 'TourStatus' });
export type TourStatus = z.infer<typeof TourStatus>;

export const TOUR_NODE_PROJECTIONS = ['flat', 'equirectangular', 'cylindrical_partial'] as const;
export const TourNodeProjection = z.enum(TOUR_NODE_PROJECTIONS).meta({ id: 'TourNodeProjection' });
export type TourNodeProjection = z.infer<typeof TourNodeProjection>;

export const HOTSPOT_KINDS = ['observation', 'info'] as const;
export const HotspotKind = z.enum(HOTSPOT_KINDS).meta({ id: 'HotspotKind' });
export type HotspotKind = z.infer<typeof HotspotKind>;

/** Which anchor kind each projection uses: flat photos use image coordinates, panoramas yaw/pitch. */
export const ANCHOR_KIND_FOR_PROJECTION: Record<TourNodeProjection, TourAnchor['kind']> = {
  flat: 'image',
  equirectangular: 'spherical',
  cylindrical_partial: 'spherical',
};

/** Maximum number of nodes in one tour (hackathon: 3–6 stops; generous ceiling). */
export const TOUR_MAX_NODES = 50;

// ── Shared pieces ────────────────────────────────────────────────────────────

const localizedShape = {
  en: z.string().trim().min(1).max(500),
  tr: z.string().trim().min(1).max(500),
};
/**
 * Author-written text in both app languages (ADR-017; 09 §6.3 step 6: labels and captions must be
 * present in English and Turkish before a tour is published). Clients show the device language.
 */
export const LocalizedText = z.object(localizedShape).meta({ id: 'LocalizedText' });
export type LocalizedText = z.infer<typeof LocalizedText>;
/** Inline nullable variant (never `.nullable()` on a schema with a component id — see README). */
const NullableLocalizedText = z.object(localizedShape).nullable();

/** Position on a flat photo: x right, y down, both 0…1 of the upright image (09 §6.2). */
export const ImageAnchor = z.object({
  kind: z.literal('image'),
  x: z.number().min(0).max(1),
  y: z.number().min(0).max(1),
}).meta({ id: 'ImageAnchor' });
export type ImageAnchor = z.infer<typeof ImageAnchor>;

/** Direction inside a panorama in degrees; yaw 0 = image centre, positive to the right (09 §6.2). */
export const SphericalAnchor = z.object({
  kind: z.literal('spherical'),
  yawDeg: z.number().min(-180).max(180),
  pitchDeg: z.number().min(-90).max(90),
}).meta({ id: 'SphericalAnchor' });
export type SphericalAnchor = z.infer<typeof SphericalAnchor>;

/** `tour_links.anchor` / `hotspots.anchor` (06 §4.8). */
export const TourAnchor = z.discriminatedUnion('kind', [ImageAnchor, SphericalAnchor]).meta({ id: 'TourAnchor' });
export type TourAnchor = z.infer<typeof TourAnchor>;

// ── GET /v1/places/{placeId}/tours ───────────────────────────────────────────

export const TourSummary = z.object({
  id: Uuid,
  placeId: Uuid,
  /** Clients show the label for this kind on every tour ("Photo walkthrough" / "360° tour"). */
  kind: TourKind,
  title: LocalizedText,
  status: TourStatus,
  version: z.number().int().min(1),
  stopCount: z.number().int().min(0),
  publishedAt: Timestamp.nullable(),
  /** Fixture tours (demo data) must be labelled "Demo fixture". */
  isFixture: z.boolean(),
}).meta({ id: 'TourSummary' });
export type TourSummary = z.infer<typeof TourSummary>;

export const TourList = z.object({
  /** Published tours of the place, newest first. */
  items: z.array(TourSummary),
}).meta({ id: 'TourList' });
export type TourList = z.infer<typeof TourList>;

// ── GET /v1/tours/{tourId} ───────────────────────────────────────────────────

/** A node image: short-lived URL plus the pixel size of the upright display version. */
export const TourMedia = z.object({
  mediaId: Uuid,
  url: z.string().min(1),
  thumbnailUrl: z.string().min(1).nullable(),
  width: z.number().int().min(1),
  height: z.number().int().min(1),
  /** The URLs stop working after this time; re-fetch the tour to get new ones. */
  expiresAt: Timestamp,
}).meta({ id: 'TourMedia' });
export type TourMedia = z.infer<typeof TourMedia>;

const checkpointRefShape = {
  id: Uuid,
  type: z.enum(CHECKPOINT_TYPES),
  name: z.string(),
};

/**
 * The published observation a hotspot opens (feature, attributes, tier, date — 07 §4.9).
 * Same record as on the place detail; never a tour-only copy.
 */
const hotspotObservationShape = {
  id: Uuid,
  featureType: FeatureType,
  /** Same attribute set as observations (AI-visible plus human-only answers such as `stepFreeRoute`). */
  attributes: ObservationAttributes,
  checkpointId: Uuid.nullable(),
  /** Verification tier (06 §4.6). */
  verificationLevel: z.enum(VERIFICATION_LEVELS),
  publicationState: z.enum(PUBLICATION_STATES),
  observedAt: Timestamp,
  publishedAt: Timestamp.nullable(),
  isFixture: z.boolean(),
};

export const Hotspot = z.object({
  id: Uuid,
  kind: HotspotKind,
  anchor: TourAnchor,
  /** Author label shown instead of the feature name; `null` = use the localized feature name. */
  label: NullableLocalizedText,
  /** Present for `kind = observation`, `null` for `info`. */
  observation: z.object(hotspotObservationShape).nullable(),
}).meta({ id: 'Hotspot' });
export type Hotspot = z.infer<typeof Hotspot>;

export const TourLink = z.object({
  id: Uuid,
  toNodeId: Uuid,
  /** Button text, e.g. "To the corridor" — movement never depends on finding an in-image arrow. */
  label: LocalizedText,
  anchor: TourAnchor,
  /**
   * Optional reference to the physical connection between the two checkpoints. Only observations
   * on that connection say whether it is usable; the link itself never does (09 §6.4).
   */
  checkpointConnectionId: Uuid.nullable(),
  connectionMode: z.enum(CONNECTION_MODES).nullable(),
}).meta({ id: 'TourLink' });
export type TourLink = z.infer<typeof TourLink>;

/**
 * Deterministic per-node summary for the text tour and VoiceOver (07 §4.9). The server sends
 * counts and the fixed reading order (hotspots top-to-bottom, left-to-right; links by target
 * stop); the client renders the sentences in the user's language (07 §1 principle 4).
 */
export const TourNodeSummary = z.object({
  stopNumber: z.number().int().min(1),
  stopCount: z.number().int().min(1),
  observationHotspotCount: z.number().int().min(0),
  infoHotspotCount: z.number().int().min(0),
  exitCount: z.number().int().min(0),
}).meta({ id: 'TourNodeSummary' });
export type TourNodeSummary = z.infer<typeof TourNodeSummary>;

export const TourNode = z.object({
  id: Uuid,
  sortIndex: z.number().int(),
  /** Also the heading of the stop in the text tour. */
  caption: LocalizedText,
  checkpoint: z.object(checkpointRefShape).nullable(),
  floorLabel: z.string().nullable(),
  projection: TourNodeProjection,
  initialYawDeg: z.number().min(-180).max(180),
  initialPitchDeg: z.number().min(-90).max(90),
  horizontalFovDeg: z.number().min(1).max(360).nullable(),
  northOffsetDeg: z.number().min(-180).max(360).nullable(),
  media: TourMedia,
  /** In reading order (see TourNodeSummary). */
  hotspots: z.array(Hotspot),
  /** Exits from this stop, ordered by the target stop. */
  links: z.array(TourLink),
  summary: TourNodeSummary,
}).meta({ id: 'TourNode' });
export type TourNode = z.infer<typeof TourNode>;

export const TourDetail = z.object({
  id: Uuid,
  placeId: Uuid,
  placeName: z.string(),
  kind: TourKind,
  title: LocalizedText,
  status: TourStatus,
  version: z.number().int().min(1),
  /** `null` only for a draft without nodes. */
  startNodeId: Uuid.nullable(),
  /** Who allowed the capture, e.g. "İAÜ Rectorate, written, 2026-11-27". */
  capturePermission: z.string(),
  publishedAt: Timestamp.nullable(),
  isFixture: z.boolean(),
  /** Ordered by `sortIndex`. */
  nodes: z.array(TourNode),
}).meta({ id: 'TourDetail' });
export type TourDetail = z.infer<typeof TourDetail>;

export const TourIdParams = z.object({ tourId: Uuid });
export type TourIdParams = z.infer<typeof TourIdParams>;

// ── Authoring (contributor; 07 §4.9) ─────────────────────────────────────────

export const CreateTourRequest = z.object({
  placeId: Uuid,
  kind: z.enum(AUTHORABLE_TOUR_KINDS),
  title: LocalizedText,
  /** Required (06 §4.8): who allowed the capture, how and when. */
  capturePermission: z.string().trim().min(3).max(300),
}).meta({ id: 'CreateTourRequest' });
export type CreateTourRequest = z.infer<typeof CreateTourRequest>;

export const CreateTourNodeRequest = z.object({
  /** A `ready` photo (flat) or panorama owned by the caller, from the presigned upload flow. */
  mediaId: Uuid,
  checkpointId: Uuid.nullable().optional(),
  projection: TourNodeProjection,
  caption: LocalizedText,
  /** Defaults to after the last node. The first node by sortIndex is the start node. */
  sortIndex: z.number().int().min(0).max(10_000).optional(),
  initialYawDeg: z.number().min(-180).max(180).optional(),
  initialPitchDeg: z.number().min(-90).max(90).optional(),
  horizontalFovDeg: z.number().min(1).max(360).optional(),
  northOffsetDeg: z.number().min(-180).max(360).optional(),
}).meta({ id: 'CreateTourNodeRequest' });
export type CreateTourNodeRequest = z.infer<typeof CreateTourNodeRequest>;

export const CreateTourLinkRequest = z.object({
  fromNodeId: Uuid,
  toNodeId: Uuid,
  label: LocalizedText,
  anchor: TourAnchor,
  checkpointConnectionId: Uuid.nullable().optional(),
}).meta({ id: 'CreateTourLinkRequest' });
export type CreateTourLinkRequest = z.infer<typeof CreateTourLinkRequest>;

export const CreateHotspotRequest = z.object({
  nodeId: Uuid,
  kind: HotspotKind,
  /** Required for `kind = observation`; must be an observation of the same place. */
  observationId: Uuid.nullable().optional(),
  anchor: TourAnchor,
  /** Required for `kind = info`. */
  label: LocalizedText.optional(),
}).meta({ id: 'CreateHotspotRequest' });
export type CreateHotspotRequest = z.infer<typeof CreateHotspotRequest>;

/** `{ id }` of a created node, link or hotspot. */
export const TourItemCreated = z.object({ id: Uuid }).meta({ id: 'TourItemCreated' });
export type TourItemCreated = z.infer<typeof TourItemCreated>;

/** The contributor's statements, same wording as the capture flow's publish step (04 §5.7). */
export const TourPublishAttestation = z.object({
  hadPermissionToCapture: z.literal(true),
  noIdentifiablePeople: z.literal(true),
  notASensitiveSpace: z.literal(true),
}).meta({ id: 'TourPublishAttestation' });

export const PublishTourRequest = z.object({
  attestation: TourPublishAttestation,
  /**
   * Must be true when any stop is at a restroom checkpoint: the contributor has reviewed those
   * images by hand (door and signage only, nobody visible — 10 §6, 06 §5).
   */
  restroomImagesReviewed: z.boolean().optional(),
}).meta({ id: 'PublishTourRequest' });
export type PublishTourRequest = z.infer<typeof PublishTourRequest>;

/**
 * Reasons a publish is refused (`409 conflict`, one `errors[]` entry each: `pointer` names the
 * node/hotspot/link, `message` is one of these codes).
 */
export const TOUR_PUBLISH_PROBLEMS = [
  'tour_has_no_nodes',
  'tour_not_draft',
  'media_not_ready',
  'media_not_metadata_stripped',
  'hotspot_observation_not_published',
  'hotspot_observation_other_place',
  'restroom_images_not_reviewed',
] as const;
export type TourPublishProblem = (typeof TOUR_PUBLISH_PROBLEMS)[number];
