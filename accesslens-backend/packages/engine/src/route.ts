/**
 * AccessPath — deterministic, profile-aware routing over a published indoor graph
 * (docs/indoor-platform/06-routing-and-localization.md). Pure: no I/O, never reads the clock.
 *
 * Rules (master prompt §9, "Path first. Evidence before confidence."):
 * - A connection only says two checkpoints are linked and how (`mode`). Whether it is usable for
 *   someone comes from published, human-reviewed evidence on it (observations + measurements) and
 *   from operational reports. Unknown is never treated as traversable: an edge whose critical
 *   conditions are unknown is only used in the separate "route with unverified conditions".
 * - A critical conflict (e.g. stairs for a step-free profile) removes the edge or checkpoint.
 * - Confirmed closures remove the element for everyone; unconfirmed or stale reports make it unknown.
 * - Costs are hop counts plus penalties — never invented distances. A length is reported only when
 *   every edge on the route has a recorded length.
 * - Ties are broken by checkpoint and connection id, so the same input always gives the same route.
 */
import { type MeasurementSet, ResolvedPlace, cmp, judgeMeasurements, parseTime } from './resolve.js';
import type { ActiveImportance, EngineObservation, Importance, Profile, RequirementId } from './types.js';

export const ROUTE_ENGINE_VERSION = 'route-1.0.0';

/** Observations attached to a connection are resolved in this bucket (`checkpointId` = `edge:<id>`). */
export const edgeBucket = (connectionId: string): string => `edge:${connectionId}`;

export const ROUTE_REPORT_CATEGORIES = [
  'elevator_out_of_service',
  'blocked_path',
  'closed_entrance',
  'closed_door',
  'temporary_obstruction',
  'construction',
  'surface_hazard',
  'other',
] as const;
export type RouteReportCategory = (typeof ROUTE_REPORT_CATEGORIES)[number];

/** Report categories that, once confirmed, close the element for everyone. */
const CLOSING_CATEGORIES: ReadonlySet<string> = new Set([
  'elevator_out_of_service',
  'blocked_path',
  'closed_entrance',
  'closed_door',
  'construction',
]);

export const ROUTE_FACTORS = ['steps', 'ramp_slope', 'clear_width', 'elevator', 'obstruction', 'surface', 'threshold', 'connection', 'report', 'entrance'] as const;
export type RouteFactor = (typeof ROUTE_FACTORS)[number];

export const ROUTE_REASONS = [
  // steps
  'STAIRS_NOT_STEP_FREE', 'ESCALATOR_NOT_STEP_FREE', 'STEPS_EXCEED_LIMIT', 'STEPS_WITHIN_LIMIT', 'STEP_COUNT_UNKNOWN',
  'ENTRANCE_NOT_STEP_FREE', 'ENTRANCE_STEP_FREE',
  // ramp
  'RAMP_TOO_STEEP', 'RAMP_SLOPE_WITHIN_LIMIT', 'RAMP_SLOPE_UNKNOWN',
  // width
  'WIDTH_BELOW_MINIMUM', 'WIDTH_WITHIN_LIMIT', 'WIDTH_UNKNOWN',
  // elevator
  'ELEVATOR_OUT_OF_SERVICE', 'ELEVATOR_IN_SERVICE', 'ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED',
  // obstruction / surface / threshold
  'OBSTRUCTION_BLOCKS_PASSAGE', 'OBSTRUCTION_REPORTED', 'SURFACE_ISSUE', 'SURFACE_CONFIRMED', 'SURFACE_UNKNOWN', 'THRESHOLD_PRESENT',
  // connection
  'CONNECTION_MODE_UNKNOWN',
  // reports
  'REPORT_CONFIRMED_CLOSURE', 'REPORT_CONFIRMED_CONDITION', 'REPORT_UNCONFIRMED', 'REPORT_STALE',
] as const;
export type RouteReason = (typeof ROUTE_REASONS)[number];

/** Why a measured condition is unknown (copied from the resolver's measurement outcome). */
export const ROUTE_UNKNOWN_DETAILS = ['NO_MEASUREMENT', 'METHOD_NOT_ACCEPTED', 'EVIDENCE_STALE', 'MEASUREMENT_BORDERLINE', 'CONFLICTING_MEASUREMENTS', 'CONFLICTING_EVIDENCE'] as const;
export type RouteUnknownDetail = (typeof ROUTE_UNKNOWN_DETAILS)[number];

// ── Input ────────────────────────────────────────────────────────────────────

export interface RouteNode {
  id: string;
  type: string;
  name: string;
  floorId: string | null;
  /** 0 = main entrance level; `null` when the checkpoint has no floor. */
  floorLevel: number | null;
}

export interface RouteEdge {
  id: string;
  fromId: string;
  toId: string;
  mode: string;
  bidirectional: boolean;
  /** Recorded length in metres with its method; `null` = not recorded (never estimated here). */
  lengthM: number | null;
}

export interface RouteReportInput {
  id: string;
  checkpointId: string | null;
  connectionId: string | null;
  category: string;
  /** Effective state at `asOf` (the caller turns overdue open reports into `stale`). */
  state: 'reported' | 'confirmed' | 'stale';
}

export interface RouteGraphInput {
  nodes: readonly RouteNode[];
  edges: readonly RouteEdge[];
  /** Published observations; those on a connection use `checkpointId = edgeBucket(connectionId)`. */
  observations: readonly EngineObservation[];
  reports: readonly RouteReportInput[];
}

export interface RouteQuery {
  fromId: string;
  toId: string;
  profile: Profile;
  /** RFC 3339; evidence freshness is judged at this time. */
  asOf: string;
}

// ── Output ───────────────────────────────────────────────────────────────────

export type AssessmentState = 'satisfied' | 'conflict' | 'unknown' | 'caveat';
/** `blocking` = applies to everyone (confirmed closure); otherwise the profile importance; `info` = note only. */
export type AssessmentSeverity = 'blocking' | ActiveImportance | 'info';

export interface RouteAssessment {
  subject: 'connection' | 'checkpoint';
  subjectId: string;
  factor: RouteFactor;
  state: AssessmentState;
  severity: AssessmentSeverity;
  requirementId: RequirementId | null;
  reason: RouteReason;
  detail: RouteUnknownDetail | null;
  value: number | string | null;
  limit: number | null;
  unit: 'count' | 'percent' | 'cm' | null;
  observationIds: string[];
  measurementIds: string[];
  reportIds: string[];
}

export interface RouteStepVia {
  connectionId: string;
  fromCheckpointId: string;
  mode: string;
  /** The connection is stored the other way round and is bidirectional. */
  reversed: boolean;
}

export interface RouteStep {
  position: number;
  checkpointId: string;
  via: RouteStepVia | null;
  /** Assessments of the connection used to arrive here and of this checkpoint. */
  assessments: RouteAssessment[];
}

export interface RoutePlan {
  kind: 'verified' | 'with_unknowns';
  steps: RouteStep[];
  hops: number;
  floorChanges: number;
  /** Sum of recorded lengths, only when every connection on the route has one. */
  lengthM: number | null;
  /** Critical conditions that are unknown on this route (0 for `verified`). */
  unknownCount: number;
  /** Non-critical mismatches with the profile (important/preferred). */
  mismatchCount: number;
}

export type RouteStatus = 'verified_route' | 'route_with_unknowns' | 'no_compatible_route' | 'not_connected' | 'same_checkpoint';

export interface AppliedConstraint {
  factor: 'steps' | 'ramp_slope' | 'clear_width' | 'surface' | 'obstruction';
  requirementId: RequirementId;
  importance: ActiveImportance;
  limit: number | null;
  unit: 'count' | 'percent' | 'cm' | null;
}

export interface RouteResult {
  status: RouteStatus;
  /** Best verified route if one exists, else the best route with unverified conditions. */
  route: RoutePlan | null;
  /** When `route` is verified: a route with fewer hops that has unverified conditions (clearly separate). */
  alternative: RoutePlan | null;
  /** For `no_compatible_route`: what excludes the shortest mapped path. Never a route to follow. */
  blockers: RouteAssessment[];
  /** Checkpoint ids of the shortest mapped path ignoring the profile (explanation only), or `null`. */
  blockedPath: string[] | null;
  constraints: AppliedConstraint[];
  routeEngineVersion: string;
  asOf: string;
}

// ── Profile → constraints ────────────────────────────────────────────────────

const ACTIVE: ReadonlySet<Importance> = new Set(['critical', 'important', 'preferred']);
const RANK: Record<ActiveImportance, number> = { critical: 3, important: 2, preferred: 1 };

function importanceOf(profile: Profile, ...ids: RequirementId[]): { id: RequirementId; importance: ActiveImportance } | null {
  let best: { id: RequirementId; importance: ActiveImportance } | null = null;
  for (const id of ids) {
    const imp = profile.settings[id];
    if (!imp || !ACTIVE.has(imp)) continue;
    const a = imp as ActiveImportance;
    if (!best || RANK[a] > RANK[best.importance]) best = { id, importance: a };
  }
  return best;
}

/** Which profile settings the route applies. A requirement without its parameter stays inactive (08 §3). */
export function routeConstraints(profile: Profile): AppliedConstraint[] {
  const out: AppliedConstraint[] = [];
  const p = profile.parameters;
  const steps = importanceOf(profile, 'R01');
  if (steps && p.maxSteps !== null && p.maxSteps !== undefined) out.push({ factor: 'steps', requirementId: steps.id, importance: steps.importance, limit: p.maxSteps, unit: 'count' });
  const ramp = importanceOf(profile, 'R03');
  if (ramp && p.maxRampSlopePercent !== null && p.maxRampSlopePercent !== undefined) out.push({ factor: 'ramp_slope', requirementId: ramp.id, importance: ramp.importance, limit: p.maxRampSlopePercent, unit: 'percent' });
  const width = importanceOf(profile, 'R09', 'R04');
  if (width && p.aidClearWidthCm !== null && p.aidClearWidthCm !== undefined) out.push({ factor: 'clear_width', requirementId: width.id, importance: width.importance, limit: p.aidClearWidthCm, unit: 'cm' });
  const obstruction = importanceOf(profile, 'R10');
  if (obstruction) out.push({ factor: 'obstruction', requirementId: obstruction.id, importance: obstruction.importance, limit: null, unit: null });
  const surface = importanceOf(profile, 'R12');
  if (surface) out.push({ factor: 'surface', requirementId: surface.id, importance: surface.importance, limit: null, unit: null });
  return out;
}

// ── Assessment ───────────────────────────────────────────────────────────────

type Subject = { subject: RouteAssessment['subject']; subjectId: string; bucket: string };

const EMPTY_EVIDENCE = { observationIds: [] as string[], measurementIds: [] as string[], reportIds: [] as string[] };

function a(
  s: Subject,
  factor: RouteFactor,
  state: AssessmentState,
  severity: AssessmentSeverity,
  reason: RouteReason,
  extra: Partial<Pick<RouteAssessment, 'requirementId' | 'detail' | 'value' | 'limit' | 'unit' | 'observationIds' | 'measurementIds' | 'reportIds'>> = {},
): RouteAssessment {
  return {
    subject: s.subject,
    subjectId: s.subjectId,
    factor,
    state,
    severity,
    requirementId: extra.requirementId ?? null,
    reason,
    detail: extra.detail ?? null,
    value: extra.value ?? null,
    limit: extra.limit ?? null,
    unit: extra.unit ?? null,
    observationIds: [...(extra.observationIds ?? EMPTY_EVIDENCE.observationIds)].sort(),
    measurementIds: [...(extra.measurementIds ?? EMPTY_EVIDENCE.measurementIds)].sort(),
    reportIds: [...(extra.reportIds ?? EMPTY_EVIDENCE.reportIds)].sort(),
  };
}

const uniq = (xs: string[]) => [...new Set(xs)];

class Assessor {
  private readonly rp: ResolvedPlace;
  private readonly constraints: Map<AppliedConstraint['factor'], AppliedConstraint>;
  private readonly reportsBy = new Map<string, RouteReportInput[]>();

  constructor(graph: RouteGraphInput, readonly applied: AppliedConstraint[], asOf: string) {
    this.rp = new ResolvedPlace(
      { placeId: 'route', isFixture: false, checkpoints: [], observations: graph.observations },
      parseTime(asOf),
    );
    this.constraints = new Map(applied.map((c) => [c.factor, c]));
    for (const r of [...graph.reports].sort((x, y) => cmp(x.id, y.id))) {
      const key = r.connectionId ? edgeBucket(r.connectionId) : r.checkpointId;
      if (!key) continue;
      const list = this.reportsBy.get(key) ?? [];
      list.push(r);
      this.reportsBy.set(key, list);
    }
  }

  private reports(s: Subject, isElevator: boolean): RouteAssessment[] {
    const out: RouteAssessment[] = [];
    for (const r of this.reportsBy.get(s.bucket) ?? []) {
      if (r.state === 'confirmed') {
        // An elevator outage only closes an elevator; elsewhere it is a condition to check.
        const closes = CLOSING_CATEGORIES.has(r.category) && (r.category !== 'elevator_out_of_service' || isElevator);
        out.push(closes
          ? a(s, 'report', 'conflict', 'blocking', 'REPORT_CONFIRMED_CLOSURE', { value: r.category, reportIds: [r.id] })
          : a(s, 'report', 'unknown', 'blocking', 'REPORT_CONFIRMED_CONDITION', { value: r.category, reportIds: [r.id] }));
      } else {
        out.push(a(s, 'report', 'unknown', 'blocking', r.state === 'stale' ? 'REPORT_STALE' : 'REPORT_UNCONFIRMED', { value: r.category, reportIds: [r.id] }));
      }
    }
    return out;
  }

  private stepsFact(bucket: string) {
    const f = this.rp.fact(bucket, 'steps.count');
    return f.state === 'value' && typeof f.value === 'number' ? f : null;
  }

  private judgeWidth(s: Subject, sets: MeasurementSet[], c: AppliedConstraint, required: boolean): RouteAssessment | null {
    const nonEmpty = sets.filter((x) => x.candidates.length > 0);
    if (nonEmpty.length === 0) {
      if (!required) return null;
      const stale = sets.some((x) => x.excludedByFreshness > 0);
      const method = sets.some((x) => x.excludedByMethod > 0);
      return a(s, 'clear_width', 'unknown', c.importance, 'WIDTH_UNKNOWN', {
        requirementId: c.requirementId, limit: c.limit, unit: 'cm', detail: stale ? 'EVIDENCE_STALE' : method ? 'METHOD_NOT_ACCEPTED' : 'NO_MEASUREMENT',
      });
    }
    const outcomes = nonEmpty.map((set) => judgeMeasurements(set, c.limit!, 'at_least'));
    const evidence = {
      observationIds: uniq(outcomes.flatMap((o) => o.all.map((x) => x.observationId))),
      measurementIds: uniq(outcomes.flatMap((o) => o.all.map((x) => x.measurementId))),
    };
    const minValue = Math.min(...nonEmpty.flatMap((x) => x.candidates.map((m) => m.value)));
    if (outcomes.some((o) => o.kind === 'fail')) return a(s, 'clear_width', 'conflict', c.importance, 'WIDTH_BELOW_MINIMUM', { requirementId: c.requirementId, limit: c.limit, unit: 'cm', value: round1(minValue), ...evidence });
    if (outcomes.every((o) => o.kind === 'pass')) return a(s, 'clear_width', 'satisfied', c.importance, 'WIDTH_WITHIN_LIMIT', { requirementId: c.requirementId, limit: c.limit, unit: 'cm', value: round1(minValue), ...evidence });
    const detail: RouteUnknownDetail = outcomes.some((o) => o.kind === 'conflicting') ? 'CONFLICTING_MEASUREMENTS' : 'MEASUREMENT_BORDERLINE';
    return a(s, 'clear_width', 'unknown', c.importance, 'WIDTH_UNKNOWN', { requirementId: c.requirementId, limit: c.limit, unit: 'cm', value: round1(minValue), detail, ...evidence });
  }

  private obstructionsAt(s: Subject): RouteAssessment[] {
    const out: RouteAssessment[] = [];
    const c = this.constraints.get('obstruction');
    for (const o of this.rp.obstructions.filter((x) => x.bucket === s.bucket)) {
      // `blocksPassage = fully` is read from the observation via the caller-provided attributes map.
      const fully = this.fullyBlocking.has(o.observationId);
      if (fully) out.push(a(s, 'obstruction', 'conflict', 'blocking', 'OBSTRUCTION_BLOCKS_PASSAGE', { observationIds: [o.observationId] }));
      else out.push(a(s, 'obstruction', c ? (c.importance === 'critical' ? 'unknown' : 'conflict') : 'caveat', c ? c.importance : 'info', 'OBSTRUCTION_REPORTED', { requirementId: c?.requirementId ?? null, observationIds: [o.observationId] }));
    }
    return out;
  }

  readonly fullyBlocking = new Set<string>();

  private surfaceAt(s: Subject): RouteAssessment | null {
    const c = this.constraints.get('surface');
    if (!c) return null;
    const f = this.rp.fact(s.bucket, 'surface.condition');
    const ids = f.evidence.map((e) => e.observationId);
    if (f.state === 'value') {
      if (f.value === 'firm_even') return a(s, 'surface', 'satisfied', c.importance, 'SURFACE_CONFIRMED', { requirementId: c.requirementId, value: f.value, observationIds: ids });
      return a(s, 'surface', 'conflict', c.importance, 'SURFACE_ISSUE', { requirementId: c.requirementId, value: String(f.value), observationIds: ids });
    }
    // Unknown surface only matters when the user made it critical; otherwise it is not listed.
    if (c.importance !== 'critical') return null;
    return a(s, 'surface', 'unknown', c.importance, 'SURFACE_UNKNOWN', { requirementId: c.requirementId, detail: f.state === 'conflicting' ? 'CONFLICTING_EVIDENCE' : f.state === 'stale' ? 'EVIDENCE_STALE' : 'NO_MEASUREMENT', observationIds: ids });
  }

  private elevatorStatus(s: Subject, buckets: string[]): RouteAssessment {
    const facts = buckets.map((b) => this.rp.fact(b, 'elevator.status')).filter((f) => f.state === 'value');
    const ids = uniq(facts.flatMap((f) => f.evidence.map((e) => e.observationId)));
    if (facts.some((f) => f.value === 'out_of_service')) return a(s, 'elevator', 'conflict', 'blocking', 'ELEVATOR_OUT_OF_SERVICE', { observationIds: ids });
    if (facts.some((f) => f.value === 'operational')) return a(s, 'elevator', 'satisfied', 'info', 'ELEVATOR_IN_SERVICE', { observationIds: ids });
    return a(s, 'elevator', 'caveat', 'info', 'ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED');
  }

  edge(e: RouteEdge, nodeType: (id: string) => string | null): RouteAssessment[] {
    const s: Subject = { subject: 'connection', subjectId: e.id, bucket: edgeBucket(e.id) };
    const out: RouteAssessment[] = [];
    const isElevator = e.mode === 'elevator' || e.mode === 'platform_lift';
    out.push(...this.reports(s, isElevator));
    if (e.mode === 'unknown') out.push(a(s, 'connection', 'unknown', 'blocking', 'CONNECTION_MODE_UNKNOWN'));

    const steps = this.constraints.get('steps');
    if (steps && (e.mode === 'stairs' || e.mode === 'escalator')) {
      const f = e.mode === 'stairs' ? this.stepsFact(s.bucket) : null;
      const ids = f ? f.evidence.map((x) => x.observationId) : [];
      if (f) {
        const n = f.value as number;
        out.push(n <= steps.limit!
          ? a(s, 'steps', 'satisfied', steps.importance, 'STEPS_WITHIN_LIMIT', { requirementId: steps.requirementId, value: n, limit: steps.limit, unit: 'count', observationIds: ids })
          : a(s, 'steps', 'conflict', steps.importance, 'STEPS_EXCEED_LIMIT', { requirementId: steps.requirementId, value: n, limit: steps.limit, unit: 'count', observationIds: ids }));
      } else if (steps.limit === 0) {
        // A stairs or escalator connection has at least one step by definition.
        out.push(a(s, 'steps', 'conflict', steps.importance, e.mode === 'stairs' ? 'STAIRS_NOT_STEP_FREE' : 'ESCALATOR_NOT_STEP_FREE', { requirementId: steps.requirementId, limit: 0, unit: 'count' }));
      } else {
        out.push(a(s, 'steps', 'unknown', steps.importance, 'STEP_COUNT_UNKNOWN', { requirementId: steps.requirementId, limit: steps.limit, unit: 'count', detail: 'NO_MEASUREMENT' }));
      }
    }

    const ramp = this.constraints.get('ramp_slope');
    if (ramp && e.mode === 'ramp') {
      const set = this.rp.measurementSet(s.bucket, 'ramp.slope_percent');
      const o = judgeMeasurements(set, ramp.limit!, 'at_most');
      const ev = { observationIds: uniq(o.all.map((x) => x.observationId)), measurementIds: uniq(o.all.map((x) => x.measurementId)) };
      const base = { requirementId: ramp.requirementId, limit: ramp.limit, unit: 'percent' as const, ...ev };
      const value = o.all.length ? round1(Math.max(...o.all.map((x) => x.value))) : null;
      if (o.kind === 'pass') out.push(a(s, 'ramp_slope', 'satisfied', ramp.importance, 'RAMP_SLOPE_WITHIN_LIMIT', { ...base, value }));
      else if (o.kind === 'fail') out.push(a(s, 'ramp_slope', 'conflict', ramp.importance, 'RAMP_TOO_STEEP', { ...base, value }));
      else out.push(a(s, 'ramp_slope', 'unknown', ramp.importance, 'RAMP_SLOPE_UNKNOWN', { ...base, value, detail: o.kind === 'none' ? o.reason : o.kind === 'conflicting' ? 'CONFLICTING_MEASUREMENTS' : 'MEASUREMENT_BORDERLINE' }));
    }

    const width = this.constraints.get('clear_width');
    if (width && ['walkway', 'door', 'ramp', 'elevator', 'platform_lift'].includes(e.mode)) {
      const sets = [this.rp.measurementSet(s.bucket, 'door.clear_width_cm'), this.rp.measurementSet(s.bucket, 'passage.clear_width_cm')];
      const w = this.judgeWidth(s, sets, width, true);
      if (w) out.push(w);
    }

    if (isElevator) {
      const ends = [e.fromId, e.toId].filter((id) => nodeType(id) === 'elevator');
      out.push(this.elevatorStatus(s, [s.bucket, ...ends]));
    }
    out.push(...this.obstructionsAt(s));
    const sf = this.surfaceAt(s);
    if (sf) out.push(sf);
    if (this.hasThreshold(s.bucket)) out.push(a(s, 'threshold', 'caveat', 'info', 'THRESHOLD_PRESENT', { observationIds: this.thresholdIds.get(s.bucket) ?? [] }));
    return out;
  }

  readonly thresholdIds = new Map<string, string[]>();
  private hasThreshold(bucket: string): boolean {
    return (this.thresholdIds.get(bucket)?.length ?? 0) > 0;
  }

  node(n: RouteNode, isStart: boolean): RouteAssessment[] {
    const s: Subject = { subject: 'checkpoint', subjectId: n.id, bucket: n.id };
    const out: RouteAssessment[] = [];
    out.push(...this.reports(s, n.type === 'elevator'));

    const steps = this.constraints.get('steps');
    if (steps) {
      const f = this.stepsFact(s.bucket);
      if (f && (f.value as number) > steps.limit!) {
        out.push(a(s, 'steps', 'conflict', steps.importance, 'STEPS_EXCEED_LIMIT', { requirementId: steps.requirementId, value: f.value as number, limit: steps.limit, unit: 'count', observationIds: f.evidence.map((x) => x.observationId) }));
      }
      // Getting in through the start entrance is part of the trip.
      if (isStart && n.type === 'entrance') {
        const sf = this.rp.fact(s.bucket, 'step_free_route');
        const ids = sf.evidence.map((x) => x.observationId);
        if (sf.state === 'value' && sf.value === 'no' && steps.limit === 0) out.push(a(s, 'entrance', 'conflict', steps.importance, 'ENTRANCE_NOT_STEP_FREE', { requirementId: steps.requirementId, observationIds: ids }));
        else if (sf.state === 'value' && sf.value === 'yes') out.push(a(s, 'entrance', 'satisfied', steps.importance, 'ENTRANCE_STEP_FREE', { requirementId: steps.requirementId, observationIds: ids }));
      }
    }

    const width = this.constraints.get('clear_width');
    if (width) {
      const door = this.rp.measurementSet(s.bucket, 'door.clear_width_cm');
      const passage = this.rp.measurementSet(s.bucket, 'passage.clear_width_cm');
      // A checkpoint with a recorded door needs its width known; a checkpoint without a door record is not judged.
      const hasDoor = this.rp.fact(s.bucket, 'door.operation').state !== 'none' || this.doorBuckets.has(s.bucket);
      const w = this.judgeWidth(s, [door, passage], width, hasDoor);
      if (w) out.push(w);
    }

    if (n.type === 'elevator') {
      const st = this.elevatorStatus(s, [s.bucket]);
      if (st.state === 'conflict') out.push(st);
    }
    out.push(...this.obstructionsAt(s));
    const sf = this.surfaceAt(s);
    if (sf) out.push(sf);
    if (this.hasThreshold(s.bucket)) out.push(a(s, 'threshold', 'caveat', 'info', 'THRESHOLD_PRESENT', { observationIds: this.thresholdIds.get(s.bucket) ?? [] }));
    return out;
  }

  readonly doorBuckets = new Set<string>();
}

const round1 = (n: number) => Math.round(n * 10) / 10;

type Classification = 'excluded' | 'unknown' | 'ok';

function classify(list: readonly RouteAssessment[]): { cls: Classification; penalty: number; unknowns: number; mismatches: number } {
  let cls: Classification = 'ok';
  let penalty = 0;
  let unknowns = 0;
  let mismatches = 0;
  for (const x of list) {
    const hard = x.severity === 'blocking' || x.severity === 'critical';
    if (x.state === 'conflict') {
      if (hard) cls = 'excluded';
      else {
        mismatches += 1;
        penalty += x.severity === 'important' ? 4 : 1;
      }
    } else if (x.state === 'unknown') {
      if (hard) {
        if (cls !== 'excluded') cls = 'unknown';
        unknowns += 1;
      } else penalty += 0.25;
    }
  }
  return { cls, penalty, unknowns, mismatches };
}

// ── Search ───────────────────────────────────────────────────────────────────

interface Arc {
  edge: RouteEdge;
  from: string;
  to: string;
  reversed: boolean;
}

interface Found {
  nodes: string[];
  arcs: Arc[];
}

/** Deterministic Dijkstra. `weight` returns null for arcs that may not be used. */
function shortest(
  nodeIds: readonly string[],
  out: ReadonlyMap<string, Arc[]>,
  from: string,
  to: string,
  weight: (arc: Arc) => number | null,
): Found | null {
  const dist = new Map<string, number>([[from, 0]]);
  const prev = new Map<string, Arc>();
  const done = new Set<string>();
  const sorted = [...nodeIds].sort(cmp);
  for (;;) {
    let u: string | null = null;
    for (const id of sorted) {
      if (done.has(id) || !dist.has(id)) continue;
      if (u === null || dist.get(id)! < dist.get(u)! - 1e-9) u = id;
    }
    if (u === null) return null;
    if (u === to) break;
    done.add(u);
    for (const arc of out.get(u) ?? []) {
      if (done.has(arc.to)) continue;
      const w = weight(arc);
      if (w === null) continue;
      const d = dist.get(u)! + w;
      const cur = dist.get(arc.to);
      const better = cur === undefined || d < cur - 1e-9;
      const tie = cur !== undefined && Math.abs(d - cur) <= 1e-9 && cmp(`${u}|${arc.edge.id}`, `${prev.get(arc.to)!.from}|${prev.get(arc.to)!.edge.id}`) < 0;
      if (better || tie) {
        dist.set(arc.to, d);
        prev.set(arc.to, arc);
      }
    }
  }
  const arcs: Arc[] = [];
  let cur = to;
  while (cur !== from) {
    const arc = prev.get(cur)!;
    arcs.unshift(arc);
    cur = arc.from;
  }
  return { nodes: [from, ...arcs.map((x) => x.to)], arcs };
}

/** Plans a route from `fromId` to `toId` for the profile. Throws on unknown checkpoint ids. */
export function planRoute(graph: RouteGraphInput, query: RouteQuery): RouteResult {
  const nodes = new Map(graph.nodes.map((n) => [n.id, n]));
  if (!nodes.has(query.fromId)) throw new Error(`unknown start checkpoint ${query.fromId}`);
  if (!nodes.has(query.toId)) throw new Error(`unknown destination checkpoint ${query.toId}`);
  const applied = routeConstraints(query.profile);
  const base = { constraints: applied, routeEngineVersion: ROUTE_ENGINE_VERSION, asOf: query.asOf };

  const assessor = new Assessor(graph, applied, query.asOf);
  for (const o of graph.observations) {
    if (o.featureType === 'obstruction' && o.attributes.blocksPassage === 'fully') assessor.fullyBlocking.add(o.id);
    const bucket = o.checkpointId;
    if (!bucket || o.publicationState !== 'published' || !['confirmed', 'corrected'].includes(o.reviewState)) continue;
    if (o.featureType === 'threshold') assessor.thresholdIds.set(bucket, [...(assessor.thresholdIds.get(bucket) ?? []), o.id]);
    if (o.featureType === 'door') assessor.doorBuckets.add(bucket);
  }

  if (query.fromId === query.toId) {
    const n = nodes.get(query.fromId)!;
    const step: RouteStep = { position: 1, checkpointId: n.id, via: null, assessments: assessor.node(n, true) };
    return { ...base, status: 'same_checkpoint', route: { kind: 'verified', steps: [step], hops: 0, floorChanges: 0, lengthM: null, unknownCount: 0, mismatchCount: 0 }, alternative: null, blockers: [], blockedPath: null };
  }

  const nodeType = (id: string) => nodes.get(id)?.type ?? null;
  const edges = [...graph.edges].filter((e) => nodes.has(e.fromId) && nodes.has(e.toId)).sort((x, y) => cmp(x.id, y.id));
  const edgeAssessments = new Map(edges.map((e) => [e.id, assessor.edge(e, nodeType)]));
  const nodeAssessments = new Map([...nodes.values()].map((n) => [n.id, assessor.node(n, n.id === query.fromId)]));

  const out = new Map<string, Arc[]>();
  const add = (arc: Arc) => {
    const list = out.get(arc.from) ?? [];
    list.push(arc);
    out.set(arc.from, list);
  };
  for (const e of edges) {
    add({ edge: e, from: e.fromId, to: e.toId, reversed: false });
    if (e.bidirectional) add({ edge: e, from: e.toId, to: e.fromId, reversed: true });
  }
  for (const list of out.values()) list.sort((x, y) => cmp(x.to, y.to) || cmp(x.edge.id, y.edge.id));

  const arcInfo = (arc: Arc) => classify([...edgeAssessments.get(arc.edge.id)!, ...nodeAssessments.get(arc.to)!]);
  const startInfo = classify(nodeAssessments.get(query.fromId)!);
  const ids = [...nodes.keys()];

  const build = (found: Found, kind: RoutePlan['kind']): RoutePlan => {
    const steps: RouteStep[] = found.nodes.map((id, i) => {
      const arc = i === 0 ? null : found.arcs[i - 1]!;
      return {
        position: i + 1,
        checkpointId: id,
        via: arc ? { connectionId: arc.edge.id, fromCheckpointId: arc.from, mode: arc.edge.mode, reversed: arc.reversed } : null,
        assessments: [...(arc ? edgeAssessments.get(arc.edge.id)! : []), ...nodeAssessments.get(id)!],
      };
    });
    const all = steps.flatMap((s) => s.assessments);
    const info = classify(all);
    let floorChanges = 0;
    for (let i = 1; i < found.nodes.length; i++) {
      const p = nodes.get(found.nodes[i - 1]!)!.floorLevel, q = nodes.get(found.nodes[i]!)!.floorLevel;
      if (p !== null && q !== null && p !== q) floorChanges += 1;
    }
    const lengths = found.arcs.map((x) => x.edge.lengthM);
    return {
      kind,
      steps,
      hops: found.arcs.length,
      floorChanges,
      lengthM: lengths.length > 0 && lengths.every((l) => l !== null) ? round1(lengths.reduce((s, l) => s + l!, 0)) : null,
      unknownCount: info.unknowns,
      mismatchCount: info.mismatches,
    };
  };

  const verified = startInfo.cls === 'ok'
    ? shortest(ids, out, query.fromId, query.toId, (arc) => {
        const i = arcInfo(arc);
        return i.cls === 'ok' ? 1 + i.penalty : null;
      })
    : null;
  const withUnknowns = startInfo.cls !== 'excluded'
    ? shortest(ids, out, query.fromId, query.toId, (arc) => {
        const i = arcInfo(arc);
        return i.cls === 'excluded' ? null : 1 + i.penalty + (i.cls === 'unknown' ? 3 : 0);
      })
    : null;

  if (verified) {
    const route = build(verified, 'verified');
    // Fewest hops over every usable arc, unknown ones included without their penalty.
    const fewest = shortest(ids, out, query.fromId, query.toId, (arc) => {
      const i = arcInfo(arc);
      return i.cls === 'excluded' ? null : 1 + i.penalty;
    });
    let alternative: RoutePlan | null = null;
    if (fewest && fewest.arcs.length < verified.arcs.length) {
      const alt = build(fewest, 'with_unknowns');
      if (alt.unknownCount > 0) alternative = alt;
    }
    return { ...base, status: 'verified_route', route, alternative, blockers: [], blockedPath: null };
  }
  if (withUnknowns) {
    return { ...base, status: 'route_with_unknowns', route: build(withUnknowns, 'with_unknowns'), alternative: null, blockers: [], blockedPath: null };
  }

  // No usable route: explain with the shortest mapped path, ignoring the profile and closures.
  const mapped = shortest(ids, out, query.fromId, query.toId, () => 1);
  if (!mapped) return { ...base, status: 'not_connected', route: null, alternative: null, blockers: [], blockedPath: null };
  const blockers: RouteAssessment[] = [];
  const startHard = nodeAssessments.get(query.fromId)!.filter(isHardConflict);
  blockers.push(...startHard);
  for (const arc of mapped.arcs) {
    blockers.push(...edgeAssessments.get(arc.edge.id)!.filter(isHardConflict));
    blockers.push(...nodeAssessments.get(arc.to)!.filter(isHardConflict));
  }
  return { ...base, status: 'no_compatible_route', route: null, alternative: null, blockers, blockedPath: mapped.nodes };
}

function isHardConflict(x: RouteAssessment): boolean {
  return x.state === 'conflict' && (x.severity === 'blocking' || x.severity === 'critical');
}

/** Ensure engine observations that sit on a connection are resolved in the connection's bucket. */
export function onConnection(o: EngineObservation, connectionId: string): EngineObservation {
  return { ...o, checkpointId: edgeBucket(connectionId) };
}
