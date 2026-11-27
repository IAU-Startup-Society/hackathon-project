/**
 * Indoor spatial platform (docs/indoor-platform/04): AccessGraph published versions, AccessPath
 * routes and AccessCommunity temporary barrier reports. Additive to contract v0.
 *
 * - A published graph version is an immutable snapshot of the place's checkpoints (nodes) and
 *   connections (edges). Geometry is `schematic`: there is no trustworthy floor plan, so nodes carry
 *   no venue coordinates and clients must not draw them to scale.
 * - Routes are deterministic (no language model) and evaluated against the newest published graph
 *   version, the currently published evidence and current reports. The profile is a request body
 *   only — never stored or logged (ADR-014).
 * - Reports are operational, time-sensitive conditions, kept apart from structural evidence.
 *   Unconfirmed reports are alerts, not facts; an overdue report is `stale`, never "resolved".
 */
import { z } from 'zod';
import { ConnectionMode } from './capture.js';
import { Timestamp, Uuid } from './common.js';
import { CreateMeasurementRequest, Measurement } from './facts.js';
import { ObservationAttributes } from './observations.js';
import { CheckpointType } from './registry.js';
import { NeedsProfile, REQUIREMENT_IDS, RequirementId } from './suitability.js';

// ── Registries (shared with migration 0008_indoor_platform CHECK constraints) ─

/** How a connection length was obtained. Estimates are labelled; nothing is derived from images. */
export const CONNECTION_LENGTH_METHODS = ['tape_measure', 'laser_measure', 'measuring_wheel', 'paced_estimate'] as const;
export const ConnectionLengthMethod = z.enum(CONNECTION_LENGTH_METHODS).meta({ id: 'ConnectionLengthMethod' });

export const REPORT_CATEGORIES = [
  'elevator_out_of_service',
  'blocked_path',
  'closed_entrance',
  'closed_door',
  'temporary_obstruction',
  'construction',
  'surface_hazard',
  'other',
] as const;
export const ReportCategory = z.enum(REPORT_CATEGORIES).meta({ id: 'ReportCategory' });
export type ReportCategory = z.infer<typeof ReportCategory>;

/** Stored states. */
export const REPORT_STORED_STATES = ['reported', 'confirmed', 'resolved', 'rejected'] as const;
/** States shown to clients: `stale` = open but past its recheck time (not proof it is resolved). */
export const REPORT_STATES = ['reported', 'confirmed', 'stale', 'resolved', 'rejected'] as const;
export const ReportState = z.enum(REPORT_STATES).meta({ id: 'ReportState' });
export type ReportState = z.infer<typeof ReportState>;

/** Hours until an open report needs a recheck (from creation, or from confirmation). */
export const REPORT_RECHECK_HOURS: Record<ReportCategory, number> = {
  elevator_out_of_service: 24,
  blocked_path: 12,
  closed_entrance: 24,
  closed_door: 24,
  temporary_obstruction: 12,
  construction: 24 * 14,
  surface_hazard: 24,
  other: 24,
};

export const REPORT_NOTE_MAX = 280;

// ── Graph ────────────────────────────────────────────────────────────────────

export const IndoorGraphNode = z.object({
  checkpointId: Uuid,
  type: CheckpointType,
  name: z.string(),
  floorId: Uuid.nullable(),
  /** 0 = main entrance level, negative = below; `null` when the checkpoint has no floor. */
  floorLevel: z.number().int().nullable(),
  floorLabel: z.string().nullable(),
  isPrimaryEntrance: z.boolean(),
}).meta({ id: 'IndoorGraphNode' });
export type IndoorGraphNode = z.infer<typeof IndoorGraphNode>;

export const IndoorGraphEdge = z.object({
  connectionId: Uuid,
  fromCheckpointId: Uuid,
  toCheckpointId: Uuid,
  mode: ConnectionMode,
  isBidirectional: z.boolean(),
  /** Recorded length with its method; `null` when nobody recorded one. */
  lengthM: z.number().positive().nullable(),
  // Inline nullable enums: never `.nullable()` on a schema with a component id (README).
  lengthMethod: z.enum(CONNECTION_LENGTH_METHODS).nullable(),
}).meta({ id: 'IndoorGraphEdge' });
export type IndoorGraphEdge = z.infer<typeof IndoorGraphEdge>;

export const GraphCoverage = z.object({
  checkpoints: z.number().int().min(0),
  connections: z.number().int().min(0),
  /** Checkpoints with no connection at all: routing cannot reach them. */
  isolatedCheckpoints: z.number().int().min(0),
  unknownModeConnections: z.number().int().min(0),
  /** Connections with at least one published, reviewed observation attached (current evidence). */
  connectionsWithEvidence: z.number().int().min(0),
  floors: z.number().int().min(0),
}).meta({ id: 'GraphCoverage' });
export type GraphCoverage = z.infer<typeof GraphCoverage>;

export const IndoorGraph = z.object({
  placeId: Uuid,
  graphVersionId: Uuid,
  version: z.number().int().min(1),
  publishedAt: Timestamp,
  note: z.string().nullable(),
  /** Always `schematic` today: nodes have no trustworthy venue coordinates (docs/indoor-platform/04 §3). */
  geometry: z.literal('schematic'),
  nodes: z.array(IndoorGraphNode),
  edges: z.array(IndoorGraphEdge),
  coverage: GraphCoverage,
  isFixture: z.boolean(),
}).meta({ id: 'IndoorGraph' });
export type IndoorGraph = z.infer<typeof IndoorGraph>;

export const PublishGraphRequest = z.object({
  note: z.string().trim().min(1).max(500).optional(),
  /** Publish the snapshot of this earlier version again as a new version (rollback). */
  restoreVersion: z.number().int().min(1).optional(),
}).strict().meta({ id: 'PublishGraphRequest' });
export type PublishGraphRequest = z.infer<typeof PublishGraphRequest>;

export const GraphVersionSummary = z.object({
  graphVersionId: Uuid,
  placeId: Uuid,
  version: z.number().int().min(1),
  publishedAt: Timestamp,
  nodeCount: z.number().int().min(0),
  edgeCount: z.number().int().min(0),
  restoredFrom: z.number().int().min(1).nullable(),
  note: z.string().nullable(),
}).meta({ id: 'GraphVersionSummary' });
export type GraphVersionSummary = z.infer<typeof GraphVersionSummary>;

export const GraphVersionList = z.object({
  /** Newest first. */
  items: z.array(GraphVersionSummary),
}).meta({ id: 'GraphVersionList' });
export type GraphVersionList = z.infer<typeof GraphVersionList>;

// ── Routes ───────────────────────────────────────────────────────────────────

export const ROUTE_STATUSES = ['verified_route', 'route_with_unknowns', 'no_compatible_route', 'not_connected', 'same_checkpoint'] as const;
export const RouteStatus = z.enum(ROUTE_STATUSES).meta({ id: 'RouteStatus' });
export type RouteStatus = z.infer<typeof RouteStatus>;

export const ROUTE_FACTORS = ['steps', 'ramp_slope', 'clear_width', 'elevator', 'obstruction', 'surface', 'threshold', 'connection', 'report', 'entrance'] as const;
export const RouteFactor = z.enum(ROUTE_FACTORS).meta({ id: 'RouteFactor' });

export const ROUTE_REASONS = [
  'STAIRS_NOT_STEP_FREE', 'ESCALATOR_NOT_STEP_FREE', 'STEPS_EXCEED_LIMIT', 'STEPS_WITHIN_LIMIT', 'STEP_COUNT_UNKNOWN',
  'ENTRANCE_NOT_STEP_FREE', 'ENTRANCE_STEP_FREE',
  'RAMP_TOO_STEEP', 'RAMP_SLOPE_WITHIN_LIMIT', 'RAMP_SLOPE_UNKNOWN',
  'WIDTH_BELOW_MINIMUM', 'WIDTH_WITHIN_LIMIT', 'WIDTH_UNKNOWN',
  'ELEVATOR_OUT_OF_SERVICE', 'ELEVATOR_IN_SERVICE', 'ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED',
  'OBSTRUCTION_BLOCKS_PASSAGE', 'OBSTRUCTION_REPORTED', 'SURFACE_ISSUE', 'SURFACE_CONFIRMED', 'SURFACE_UNKNOWN', 'THRESHOLD_PRESENT',
  'CONNECTION_MODE_UNKNOWN',
  'REPORT_CONFIRMED_CLOSURE', 'REPORT_CONFIRMED_CONDITION', 'REPORT_UNCONFIRMED', 'REPORT_STALE',
] as const;
export const RouteReason = z.enum(ROUTE_REASONS).meta({ id: 'RouteReason' });

export const ROUTE_UNKNOWN_DETAILS = ['NO_MEASUREMENT', 'METHOD_NOT_ACCEPTED', 'EVIDENCE_STALE', 'MEASUREMENT_BORDERLINE', 'CONFLICTING_MEASUREMENTS', 'CONFLICTING_EVIDENCE'] as const;
export const RouteUnknownDetail = z.enum(ROUTE_UNKNOWN_DETAILS).meta({ id: 'RouteUnknownDetail' });

export const RouteAssessment = z.object({
  subject: z.enum(['connection', 'checkpoint']),
  subjectId: Uuid,
  factor: RouteFactor,
  /** `caveat` = worth knowing, does not change the route class. */
  state: z.enum(['satisfied', 'conflict', 'unknown', 'caveat']),
  /** `blocking` = applies to everyone (closures, unknown connection type); else the profile importance. */
  severity: z.enum(['blocking', 'critical', 'important', 'preferred', 'info']),
  requirementId: z.enum(REQUIREMENT_IDS).nullable(),
  reason: RouteReason,
  detail: z.enum(ROUTE_UNKNOWN_DETAILS).nullable(),
  value: z.union([z.number(), z.string()]).nullable(),
  limit: z.number().nullable(),
  unit: z.enum(['count', 'percent', 'cm']).nullable(),
  observationIds: z.array(Uuid),
  measurementIds: z.array(Uuid),
  reportIds: z.array(Uuid),
}).meta({ id: 'RouteAssessment' });
export type RouteAssessment = z.infer<typeof RouteAssessment>;

export const RouteStep = z.object({
  position: z.number().int().min(1),
  checkpointId: Uuid,
  via: z.object({
    connectionId: Uuid,
    fromCheckpointId: Uuid,
    mode: ConnectionMode,
    /** The connection was recorded the other way round (it is bidirectional). */
    reversed: z.boolean(),
  }).nullable(),
  assessments: z.array(RouteAssessment),
}).meta({ id: 'RouteStep' });
export type RouteStep = z.infer<typeof RouteStep>;

const routePlanShape = {
  /** `verified`: every critical condition has positive evidence. `with_unknowns`: some are unknown. */
  kind: z.enum(['verified', 'with_unknowns']),
  steps: z.array(RouteStep),
  hops: z.number().int().min(0),
  floorChanges: z.number().int().min(0),
  /** Only when every connection has a recorded length; never estimated. */
  lengthM: z.number().nullable(),
  unknownCount: z.number().int().min(0),
  mismatchCount: z.number().int().min(0),
};
export const RoutePlan = z.object(routePlanShape).meta({ id: 'RoutePlan' });
const NullableRoutePlan = z.object(routePlanShape).nullable();
export type RoutePlan = z.infer<typeof RoutePlan>;

export const AppliedConstraint = z.object({
  factor: z.enum(['steps', 'ramp_slope', 'clear_width', 'surface', 'obstruction']),
  requirementId: RequirementId,
  importance: z.enum(['critical', 'important', 'preferred']),
  limit: z.number().nullable(),
  unit: z.enum(['count', 'percent', 'cm']).nullable(),
}).meta({ id: 'AppliedConstraint' });

export const RouteCheckpointRef = z.object({
  checkpointId: Uuid,
  name: z.string(),
  type: CheckpointType,
  floorLevel: z.number().int().nullable(),
  floorLabel: z.string().nullable(),
  /** First stop of the newest published tour taken at this checkpoint (journey preview), if any. */
  tourStop: z.object({ tourId: Uuid, nodeId: Uuid }).nullable(),
}).meta({ id: 'RouteCheckpointRef' });
export type RouteCheckpointRef = z.infer<typeof RouteCheckpointRef>;

export const PlanRouteRequest = z.object({
  fromCheckpointId: Uuid,
  toCheckpointId: Uuid,
  profile: NeedsProfile,
  asOf: Timestamp.optional(),
}).strict().meta({ id: 'PlanRouteRequest' });
export type PlanRouteRequest = z.infer<typeof PlanRouteRequest>;

export const RouteResponse = z.object({
  placeId: Uuid,
  isFixture: z.boolean(),
  graphVersionId: Uuid,
  graphVersion: z.number().int().min(1),
  /** Revision of the place's reports used (compare with `ReportList.revision` to know when to re-plan). */
  reportsRevision: z.string(),
  status: RouteStatus,
  route: NullableRoutePlan,
  /** With `verified_route` only: fewer hops but unverified conditions — shown separately, never merged. */
  alternative: NullableRoutePlan,
  /** With `no_compatible_route`: what excludes the shortest mapped path. */
  blockers: z.array(RouteAssessment),
  /** Shortest mapped path ignoring the profile — explanation only, never instructions. */
  blockedPath: z.array(Uuid).nullable(),
  constraints: z.array(AppliedConstraint),
  /** Every checkpoint mentioned in this response. */
  checkpoints: z.array(RouteCheckpointRef),
  routeEngineVersion: z.string(),
  catalogVersion: z.string(),
  asOf: Timestamp,
}).meta({ id: 'RouteResponse' });
export type RouteResponse = z.infer<typeof RouteResponse>;

// ── Reports ──────────────────────────────────────────────────────────────────

export const BarrierReport = z.object({
  id: Uuid,
  placeId: Uuid,
  /** Exactly one of `checkpointId` / `connectionId`. */
  checkpointId: Uuid.nullable(),
  connectionId: Uuid.nullable(),
  category: ReportCategory,
  state: ReportState,
  /** Clearly labelled test report (demo/rehearsal) — never a real condition. */
  isTest: z.boolean(),
  /** Free text, shown only to contributors and the reporter (may contain personal details). */
  note: z.string().nullable(),
  reportedAt: Timestamp,
  confirmedAt: Timestamp.nullable(),
  resolvedAt: Timestamp.nullable(),
  recheckAfter: Timestamp,
  updatedAt: Timestamp,
  /** Later reports of the same condition that were merged into this one. */
  corroborations: z.number().int().min(0),
  reportedByMe: z.boolean(),
}).meta({ id: 'BarrierReport' });
export type BarrierReport = z.infer<typeof BarrierReport>;

export const CreateReportRequest = z.object({
  checkpointId: Uuid.optional(),
  connectionId: Uuid.optional(),
  category: ReportCategory,
  note: z.string().trim().min(1).max(REPORT_NOTE_MAX).optional(),
  isTest: z.boolean().optional(),
}).strict().meta({ id: 'CreateReportRequest' });
export type CreateReportRequest = z.infer<typeof CreateReportRequest>;

export const CreateReportResponse = z.object({
  report: BarrierReport,
  /** An open report of the same category on the same spot existed; it was corroborated instead. */
  duplicate: z.boolean(),
}).meta({ id: 'CreateReportResponse' });
export type CreateReportResponse = z.infer<typeof CreateReportResponse>;

export const ReviewReportRequest = z.object({
  action: z.enum(['confirm', 'resolve', 'reject']),
}).strict().meta({ id: 'ReviewReportRequest' });
export type ReviewReportRequest = z.infer<typeof ReviewReportRequest>;

export const ReportIdParams = z.object({ reportId: Uuid });
export type ReportIdParams = z.infer<typeof ReportIdParams>;

export const ListReportsQuery = z.object({
  /** Also return resolved/rejected reports of the last 7 days. */
  includeClosed: z.enum(['true', 'false']).optional(),
});
export type ListReportsQuery = z.infer<typeof ListReportsQuery>;

export const ReportList = z.object({
  items: z.array(BarrierReport),
  /** Changes whenever a report of the place changes; poll and compare. */
  revision: z.string(),
  asOf: Timestamp,
}).meta({ id: 'ReportList' });
export type ReportList = z.infer<typeof ReportList>;

// ── Evidence on a connection (contributor-entered, published with the next graph version) ─

/** Feature types that describe a connection (passage, door, ramp, stairs…). */
export const CONNECTION_EVIDENCE_FEATURES = [
  'passage', 'passage_narrowing', 'door', 'ramp', 'stairs', 'step', 'threshold', 'surface', 'elevator', 'platform_lift', 'obstruction',
] as const;

export const ConnectionIdParams = z.object({ placeId: Uuid, connectionId: Uuid });
export type ConnectionIdParams = z.infer<typeof ConnectionIdParams>;

export const AddConnectionEvidenceRequest = z.object({
  featureType: z.enum(CONNECTION_EVIDENCE_FEATURES),
  attributes: ObservationAttributes.optional(),
  /** Optional physical measurement. Units, method and uncertainty are stored; images are never measured. */
  measurement: CreateMeasurementRequest.optional(),
  observedAt: Timestamp.optional(),
}).strict().meta({ id: 'AddConnectionEvidenceRequest' });
export type AddConnectionEvidenceRequest = z.infer<typeof AddConnectionEvidenceRequest>;

export const ConnectionEvidence = z.object({
  observationId: Uuid,
  connectionId: Uuid,
  featureType: z.enum(CONNECTION_EVIDENCE_FEATURES),
  attributes: z.record(z.string(), z.unknown()),
  /** `private` until a contributor publishes the next graph version. */
  publicationState: z.enum(['private', 'published']),
  observedAt: Timestamp,
  measurements: z.array(Measurement),
}).meta({ id: 'ConnectionEvidence' });
export type ConnectionEvidence = z.infer<typeof ConnectionEvidence>;

export const ConnectionEvidenceList = z.object({
  /** Published evidence for everyone; contributors also see unpublished drafts. */
  items: z.array(ConnectionEvidence),
}).meta({ id: 'ConnectionEvidenceList' });
export type ConnectionEvidenceList = z.infer<typeof ConnectionEvidenceList>;
