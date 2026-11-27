/**
 * Fact resolution (08 §6): eligibility, evidence tiers, freshness, conflicts and measurement intervals.
 * Everything is a function of (PlaceFacts, asOf). The system clock is never read.
 */
import type {
  EngineCheckpoint,
  EngineMeasurement,
  EngineObservation,
  EvidenceRef,
  EvidenceTier,
  FactValue,
  NoteCode,
  PlaceFacts,
} from './types.js';

/** Bucket id for place-level facts (observations without a checkpoint, and every `place_survey`). */
export const PLACE_BUCKET = '__place__';

const DAY_MS = 86_400_000;

export const ELIGIBLE_REVIEW_STATES = new Set(['confirmed', 'corrected']);
export const ELIGIBLE_ORIGINS = new Set(['manual', 'ai_suggested', 'venue_declared']);
/** 08 §6.1 rule 5. AR and visual estimates stay excluded until validated (Phase 07). */
export const ACCEPTED_MEASUREMENT_METHODS = new Set(['tape_measure', 'laser_measure', 'digital_level', 'inclinometer_app', 'venue_declared']);

/** Provisional default uncertainties (08 §6.4) — to be validated in Phase 07. Slope values in percentage points. */
export function defaultUncertainty(method: string, dimension: 'length_cm' | 'slope_percent'): number {
  if (dimension === 'slope_percent') {
    if (method === 'digital_level') return 0.5;
    return 1.0; // inclinometer_app, venue_declared and anything else accepted
  }
  return 1.0; // tape_measure, laser_measure, venue_declared: ±1 cm
}

export type TemporalClass = 'structural' | 'operational' | 'temporary' | 'route_check';

/** Add calendar months in UTC (24-month structural window). */
function addMonthsUtc(ms: number, months: number): number {
  const d = new Date(ms);
  const day = d.getUTCDate();
  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() + months);
  const lastDay = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
  d.setUTCDate(Math.min(day, lastDay));
  return d.getTime();
}

/** Freshness window end (exclusive) for evidence observed at `observedAt` (08 §6.5). */
export function freshUntil(cls: TemporalClass, observedAt: number, validUntil: number | null): number {
  switch (cls) {
    case 'structural':
      return addMonthsUtc(observedAt, 24);
    case 'operational':
      return observedAt + 30 * DAY_MS;
    case 'temporary':
      return validUntil ?? observedAt + 7 * DAY_MS;
    case 'route_check':
      return observedAt + 7 * DAY_MS;
  }
}

export function parseTime(s: string): number {
  const t = Date.parse(s);
  if (Number.isNaN(t)) throw new Error(`Invalid timestamp: ${s}`);
  return t;
}

export function tierOf(o: EngineObservation): EvidenceTier {
  if (o.verificationLevel === 'professionally_verified') return 4;
  if (o.verificationLevel === 'community_corroborated') return 3;
  return 2; // contributor confirmed, or venue declared (same weight, always labelled)
}

/** Rules 1–3 of 08 §6.1 plus "existed at asOf". Freshness (rule 4) is per fact, see `freshUntil`. */
export function isBaseEligible(o: EngineObservation, asOf: number): boolean {
  return (
    o.publicationState === 'published' &&
    ELIGIBLE_REVIEW_STATES.has(o.reviewState) &&
    ELIGIBLE_ORIGINS.has(o.origin) &&
    o.supersededBy === null &&
    parseTime(o.observedAt) <= asOf
  );
}

/** An `outdated` verification at the same or higher tier marks the observation stale (08 §6.4 rule 4). */
function markedOutdated(o: EngineObservation, tier: EvidenceTier, asOf: number): boolean {
  return o.verifications.some((v) => v.verdict === 'outdated' && v.tier >= tier && parseTime(v.createdAt) <= asOf);
}

// ── Assertions: what each observation says ────────────────────────────────────

interface Assertion {
  bucket: string;
  key: string;
  value: FactValue;
  cls: TemporalClass;
}

const DISPUTED = Symbol('disputed');

/** Fact keys whose top-tier disagreements are settled by recency (08 §6.4 rule 3). */
const OPERATIONAL_KEYS = new Set(['elevator.status']);

function str(v: unknown): string | null {
  return typeof v === 'string' ? v : null;
}

function handrailSidesFromPresence(left: unknown, right: unknown): string | null {
  const l = str(left), r = str(right);
  if (l === 'present' && r === 'present') return 'both';
  if ((l === 'present' && r === 'absent') || (l === 'absent' && r === 'present')) return 'one';
  if (l === 'absent' && r === 'absent') return 'none';
  if (l === 'present' || r === 'present') return 'at_least_one';
  return null;
}

/** 08 §6.3 — feature type + attributes → fact assertions. Unknown or `unclear` values produce nothing. */
function assertionsOf(o: EngineObservation): Assertion[] {
  const a = o.attributes;
  const bucket = o.featureType === 'place_survey' ? PLACE_BUCKET : (o.checkpointId ?? PLACE_BUCKET);
  const cls = (['structural', 'operational', 'temporary', 'route_check'].includes(o.temporalClass)
    ? o.temporalClass
    : 'structural') as TemporalClass;
  const out: Assertion[] = [];
  const push = (key: string, value: FactValue | null, c: TemporalClass = cls) => {
    if (value !== null) out.push({ bucket, key, value, cls: c });
  };
  switch (o.featureType) {
    case 'entrance': {
      const sf = str(a.stepFreeRoute);
      push('step_free_route', sf === 'yes' || sf === 'no' ? sf : null);
      const via = str(a.via);
      push('step_free_via', via && ['level', 'ramp', 'platform_lift', 'elevator'].includes(via) ? via : null);
      break;
    }
    case 'stairs':
    case 'step': {
      const n = a.visibleStepCount;
      push('steps.count', typeof n === 'number' && Number.isInteger(n) && n >= 0 ? n : null);
      if (o.featureType === 'stairs') push('handrail.sides', handrailSidesFromPresence(a.handrailLeft, a.handrailRight));
      break;
    }
    case 'handrail': {
      const s = str(a.sides);
      push('handrail.sides', s === 'both' ? 'both' : s === 'left' || s === 'right' ? 'at_least_one' : null);
      break;
    }
    case 'ramp':
      push('ramp.present', true);
      break;
    case 'door': {
      const op = str(a.doorOperation);
      push('door.operation', op && op !== 'unclear' ? op : null);
      break;
    }
    case 'elevator': {
      push('elevator.present', true);
      const s = str(a.status);
      // Status is operational evidence (30-day window) even though presence is structural.
      push('elevator.status', s === 'operational' || s === 'out_of_service' ? s : null, 'operational');
      break;
    }
    case 'surface': {
      const c = str(a.condition);
      push('surface.condition', c && ['firm_even', 'uneven', 'loose', 'damaged'].includes(c) ? c : null);
      break;
    }
    case 'seating':
      push('seating.present', true);
      break;
    case 'accessible_restroom':
      push('restroom.accessible_designated', a.designated === 'yes' || a.designated === true ? true : null);
      break;
    case 'place_survey': {
      const lc = a.levelCount;
      push('place.level_count', typeof lc === 'number' && Number.isInteger(lc) && lc >= 1 ? lc : null);
      push('place.accessible_restroom_absent', a.accessibleRestroomAbsent === true ? true : null);
      push('place.seating_absent', a.seatingAbsent === true ? true : null);
      // Not yet in the 07 §5.2 registry; read when present so ELEVATOR_ABSENT is reachable (see phase-03 notes).
      push('place.elevator_absent', a.elevatorAbsent === true ? true : null);
      break;
    }
    default:
      break;
  }
  // A measured step count is an assertion too.
  for (const m of o.measurements) {
    if (m.quantity === 'step_count' && m.unit === 'count' && ACCEPTED_MEASUREMENT_METHODS.has(m.method) && Number.isInteger(m.value) && m.value >= 0) {
      out.push({ bucket, key: 'steps.count', value: m.value, cls });
    }
  }
  return out;
}

// ── Resolved facts ────────────────────────────────────────────────────────────

export interface ResolvedFact {
  key: string;
  /** `value`: decided; `conflicting`: top-tier structural disagreement; `stale`: only out-of-window evidence; `none`: nothing. */
  state: 'value' | 'conflicting' | 'stale' | 'none';
  value: FactValue | null;
  tier: EvidenceTier | null;
  evidence: EvidenceRef[];
  notes: NoteCode[];
}

const NO_FACT = (key: string): ResolvedFact => ({ key, state: 'none', value: null, tier: null, evidence: [], notes: [] });

export interface MeasurementCandidate {
  observationId: string;
  measurementId: string;
  observedAt: string;
  tier: EvidenceTier;
  /** Converted to cm (lengths) or percent (slopes). */
  value: number;
  uncertainty: number;
  low: number;
  high: number;
  venueDeclared: boolean;
}

export interface MeasurementSet {
  key: string;
  candidates: MeasurementCandidate[];
  excludedByMethod: number;
  excludedByFreshness: number;
}

interface Claim {
  value: FactValue | typeof DISPUTED;
  tier: EvidenceTier;
  time: number;
  observationId: string;
  observedAt: string;
  venueDeclared: boolean;
}

/** Measurement routing: (featureType, quantity) → measurement key (08 §6.3). */
function measurementKey(featureType: string, quantity: string): { key: string; dimension: 'length_cm' | 'slope_percent' } | null {
  if (quantity === 'clear_width') {
    if (featureType === 'door' || featureType === 'entrance' || featureType === 'accessible_restroom') return { key: 'door.clear_width_cm', dimension: 'length_cm' };
    if (featureType === 'passage' || featureType === 'passage_narrowing') return { key: 'passage.clear_width_cm', dimension: 'length_cm' };
    return null;
  }
  if (quantity === 'slope' && featureType === 'ramp') return { key: 'ramp.slope_percent', dimension: 'slope_percent' };
  if (quantity === 'turning_diameter' && featureType === 'accessible_restroom') return { key: 'restroom.turning_diameter_cm', dimension: 'length_cm' };
  return null;
}

function convert(m: EngineMeasurement, dimension: 'length_cm' | 'slope_percent'): { value: number; uncertainty: number } | null {
  const u = m.uncertainty;
  if (dimension === 'length_cm') {
    if (m.unit === 'cm') return { value: m.value, uncertainty: u ?? defaultUncertainty(m.method, dimension) };
    if (m.unit === 'mm') return { value: m.value / 10, uncertainty: u !== null ? u / 10 : defaultUncertainty(m.method, dimension) };
    return null;
  }
  if (m.unit === 'percent') return { value: m.value, uncertainty: u ?? defaultUncertainty(m.method, dimension) };
  if (m.unit === 'degrees') {
    const pct = (deg: number) => Math.tan((deg * Math.PI) / 180) * 100;
    const value = pct(m.value);
    if (u === null) return { value, uncertainty: defaultUncertainty(m.method, dimension) };
    return { value, uncertainty: Math.max(pct(m.value + u) - value, value - pct(m.value - u)) };
  }
  return null;
}

export interface ActiveObstruction {
  observationId: string;
  bucket: string;
  observedAt: string;
  tier: EvidenceTier;
}

export interface RouteCheck {
  observationId: string;
  bucket: string;
  observedAt: string;
  tier: EvidenceTier;
}

/**
 * All resolved facts of a place at `asOf`. Buckets are checkpoint ids plus PLACE_BUCKET.
 * Facts never mix buckets, which keeps entrance results independent (invariant 7).
 */
export class ResolvedPlace {
  readonly checkpoints: readonly EngineCheckpoint[];
  readonly hasAnyEligibleEvidence: boolean;
  private readonly facts = new Map<string, ResolvedFact>();
  private readonly measurements = new Map<string, MeasurementSet>();
  readonly obstructions: ActiveObstruction[] = [];
  readonly routeChecks: RouteCheck[] = [];

  constructor(place: PlaceFacts, readonly asOf: number) {
    this.checkpoints = [...place.checkpoints].sort((a, b) => cmp(a.id, b.id));
    const claims = new Map<string, Claim[]>();
    const staleKeys = new Set<string>();
    const ops = new Map<string, boolean>();
    let anyEligible = false;

    // Deterministic order regardless of input order.
    const observations = [...place.observations].sort((a, b) => cmp(a.id, b.id));
    for (const o of observations) {
      if (!isBaseEligible(o, asOf)) continue;
      const tier = tierOf(o);
      const observedAtMs = parseTime(o.observedAt);
      const validUntilMs = o.validUntil === null ? null : parseTime(o.validUntil);
      const outdated = markedOutdated(o, tier, asOf);
      const venueDeclared = o.origin === 'venue_declared';
      const bucket = o.featureType === 'place_survey' ? PLACE_BUCKET : (o.checkpointId ?? PLACE_BUCKET);
      let contributed = false;

      // Temporary and route-check observations are instances, not resolved facts.
      if (o.featureType === 'obstruction') {
        const resolved = o.verifications.some((v) => v.verdict === 'resolved' && parseTime(v.createdAt) <= asOf);
        if (!outdated && !resolved && asOf < freshUntil('temporary', observedAtMs, validUntilMs)) {
          this.obstructions.push({ observationId: o.id, bucket, observedAt: o.observedAt, tier });
          contributed = true;
        }
      } else if (o.featureType === 'route_check') {
        if ((o.attributes.clear === 'yes' || o.attributes.clear === true) && !outdated && asOf < freshUntil('route_check', observedAtMs, validUntilMs)) {
          this.routeChecks.push({ observationId: o.id, bucket, observedAt: o.observedAt, tier });
          contributed = true;
        }
      }

      for (const as of assertionsOf(o)) {
        const id = `${as.bucket}|${as.key}`;
        const fresh = !outdated && (validUntilMs === null || validUntilMs > asOf) && asOf < freshUntil(as.cls, observedAtMs, validUntilMs);
        if (!fresh) {
          staleKeys.add(id);
          continue;
        }
        contributed = true;
        if (OPERATIONAL_KEYS.has(as.key) || as.cls === 'operational' || as.cls === 'temporary') ops.set(id, true);
        push(claims, id, { value: as.value, tier, time: observedAtMs, observationId: o.id, observedAt: o.observedAt, venueDeclared });
        // A dispute counts as a disagreeing assertion at the disputer's tier (08 §6.4 rule 4).
        for (const v of o.verifications) {
          if (v.verdict === 'dispute' && parseTime(v.createdAt) <= asOf) {
            push(claims, id, { value: DISPUTED, tier: v.tier, time: parseTime(v.createdAt), observationId: o.id, observedAt: o.observedAt, venueDeclared: false });
          }
        }
      }

      for (const m of o.measurements) {
        const route = measurementKey(o.featureType, m.quantity);
        if (!route) continue;
        const id = `${bucket}|${route.key}`;
        const set = this.measurements.get(id) ?? { key: route.key, candidates: [], excludedByMethod: 0, excludedByFreshness: 0 };
        this.measurements.set(id, set);
        if (!ACCEPTED_MEASUREMENT_METHODS.has(m.method)) {
          set.excludedByMethod += 1;
          continue;
        }
        const fresh = !outdated && (validUntilMs === null || validUntilMs > asOf) && asOf < freshUntil('structural', observedAtMs, validUntilMs) && parseTime(m.measuredAt) <= asOf;
        if (!fresh) {
          set.excludedByFreshness += 1;
          continue;
        }
        const conv = convert(m, route.dimension);
        if (!conv || !Number.isFinite(conv.value) || !Number.isFinite(conv.uncertainty)) continue;
        contributed = true;
        set.candidates.push({
          observationId: o.id,
          measurementId: m.id,
          observedAt: o.observedAt,
          tier,
          value: conv.value,
          uncertainty: conv.uncertainty,
          low: conv.value - conv.uncertainty,
          high: conv.value + conv.uncertainty,
          venueDeclared,
        });
      }
      if (contributed) anyEligible = true;
    }

    this.hasAnyEligibleEvidence = anyEligible;
    for (const [id, list] of claims) this.facts.set(id, resolveClaims(id.split('|')[1]!, list, ops.get(id) === true));
    for (const id of staleKeys) {
      if (!this.facts.has(id)) this.facts.set(id, { ...NO_FACT(id.split('|')[1]!), state: 'stale' });
    }
    for (const set of this.measurements.values()) set.candidates.sort((a, b) => cmp(a.measurementId, b.measurementId));
  }

  /** Every resolved categorical fact, as [bucket, fact], sorted. */
  allFacts(): [string, ResolvedFact][] {
    return [...this.facts.entries()]
      .map(([id, f]): [string, ResolvedFact] => [id.slice(0, id.length - f.key.length - 1), f])
      .sort((a, b) => cmp(a[0], b[0]) || cmp(a[1].key, b[1].key));
  }

  /** Every measurement set, as [bucket, set], sorted. */
  allMeasurementSets(): [string, MeasurementSet][] {
    return [...this.measurements.entries()]
      .map(([id, set]): [string, MeasurementSet] => [id.slice(0, id.length - set.key.length - 1), set])
      .sort((a, b) => cmp(a[0], b[0]) || cmp(a[1].key, b[1].key));
  }

  fact(bucket: string, key: string): ResolvedFact {
    return this.facts.get(`${bucket}|${key}`) ?? NO_FACT(key);
  }

  measurementSet(bucket: string, key: string): MeasurementSet {
    return this.measurements.get(`${bucket}|${key}`) ?? { key, candidates: [], excludedByMethod: 0, excludedByFreshness: 0 };
  }

  /** Buckets (checkpoint ids or PLACE_BUCKET) where `key` resolved to `value`. */
  bucketsWith(key: string, value: FactValue): string[] {
    const out: string[] = [];
    for (const [id, f] of this.facts) {
      if (f.state === 'value' && f.value === value && id.endsWith(`|${key}`)) out.push(id.slice(0, id.length - key.length - 1));
    }
    return out.sort(cmp);
  }

  /** Buckets where `key` has any fact (value, conflicting or stale). */
  bucketsWithAny(key: string): string[] {
    const out: string[] = [];
    for (const [id, f] of this.facts) if (f.state !== 'none' && id.endsWith(`|${key}`)) out.push(id.slice(0, id.length - key.length - 1));
    return out.sort(cmp);
  }

  /** Buckets with any measurement record (including excluded ones) for `key`. */
  bucketsWithMeasurements(key: string): string[] {
    const out: string[] = [];
    for (const [id, set] of this.measurements) if (set.key === key) out.push(id.slice(0, id.length - key.length - 1));
    return out.sort(cmp);
  }
}

function push<T>(map: Map<string, T[]>, key: string, value: T): void {
  const list = map.get(key);
  if (list) list.push(value);
  else map.set(key, [value]);
}

export function cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** 08 §6.4: keep the highest tier; agreement → value; disagreement → newest (operational) or conflicting (structural). */
function resolveClaims(key: string, claims: Claim[], operational: boolean): ResolvedFact {
  const top = Math.max(...claims.map((c) => c.tier)) as EvidenceTier;
  const topClaims = claims.filter((c) => c.tier === top);
  const values = new Set(topClaims.map((c) => c.value));
  const notes: NoteCode[] = [];
  const evidenceOf = (list: Claim[]): EvidenceRef[] =>
    dedupe(list).map((c) => ({ observationId: c.observationId, measurementId: null, observedAt: c.observedAt, tier: c.tier }));

  if (values.size === 1) {
    const value = topClaims[0]!.value;
    if (value === DISPUTED) return { key, state: 'conflicting', value: null, tier: top, evidence: evidenceOf(topClaims), notes };
    if (claims.some((c) => c.tier < top && c.value !== value)) notes.push('LOWER_TIER_DISAGREEMENT');
    if (topClaims.every((c) => c.venueDeclared)) notes.push('VENUE_DECLARED_ONLY');
    return { key, state: 'value', value, tier: top, evidence: evidenceOf(topClaims), notes };
  }
  if (operational) {
    const newest = [...topClaims].sort((a, b) => b.time - a.time || cmp(b.observationId, a.observationId))[0]!;
    notes.push('SUPERSEDED_BY_NEWER_REPORT');
    if (newest.value === DISPUTED) return { key, state: 'conflicting', value: null, tier: top, evidence: evidenceOf(topClaims), notes };
    if (newest.venueDeclared) notes.push('VENUE_DECLARED_ONLY');
    return { key, state: 'value', value: newest.value, tier: top, evidence: evidenceOf([newest]), notes };
  }
  return { key, state: 'conflicting', value: null, tier: top, evidence: evidenceOf(topClaims), notes };
}

function dedupe(list: Claim[]): Claim[] {
  const seen = new Set<string>();
  const out: Claim[] = [];
  for (const c of [...list].sort((a, b) => cmp(a.observationId, b.observationId))) {
    if (seen.has(c.observationId)) continue;
    seen.add(c.observationId);
    out.push(c);
  }
  return out;
}

// ── Measurement thresholds (08 §6.4) ──────────────────────────────────────────

export type MeasuredOutcome =
  | { kind: 'pass' | 'fail'; decisive: MeasurementCandidate[]; all: MeasurementCandidate[] }
  | { kind: 'conflicting'; decisive: MeasurementCandidate[]; all: MeasurementCandidate[] }
  | { kind: 'borderline'; decisive: []; all: MeasurementCandidate[] }
  | { kind: 'none'; reason: 'NO_MEASUREMENT' | 'METHOD_NOT_ACCEPTED' | 'EVIDENCE_STALE'; decisive: []; all: [] };

/** `direction = 'at_least'` for widths/diameters (≥ limit), `'at_most'` for slopes (≤ limit). */
export function judgeMeasurements(set: MeasurementSet, limit: number, direction: 'at_least' | 'at_most'): MeasuredOutcome {
  if (set.candidates.length === 0) {
    if (set.excludedByFreshness > 0) return { kind: 'none', reason: 'EVIDENCE_STALE', decisive: [], all: [] };
    if (set.excludedByMethod > 0) return { kind: 'none', reason: 'METHOD_NOT_ACCEPTED', decisive: [], all: [] };
    return { kind: 'none', reason: 'NO_MEASUREMENT', decisive: [], all: [] };
  }
  const verdict = (c: MeasurementCandidate): 'pass' | 'fail' | 'borderline' => {
    if (direction === 'at_least') return c.low >= limit ? 'pass' : c.high < limit ? 'fail' : 'borderline';
    return c.high <= limit ? 'pass' : c.low > limit ? 'fail' : 'borderline';
  };
  const tiers = [...new Set(set.candidates.map((c) => c.tier))].sort((a, b) => b - a);
  for (const t of tiers) {
    const decisive = set.candidates.filter((c) => c.tier === t && verdict(c) !== 'borderline');
    if (decisive.length === 0) continue;
    const kinds = new Set(decisive.map(verdict));
    if (kinds.size > 1) return { kind: 'conflicting', decisive, all: set.candidates };
    return { kind: [...kinds][0] as 'pass' | 'fail', decisive, all: set.candidates };
  }
  return { kind: 'borderline', decisive: [], all: set.candidates };
}
