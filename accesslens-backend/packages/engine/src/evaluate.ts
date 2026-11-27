/**
 * Deterministic evaluation (08 §7–8). `evaluate(place, profile, asOf, versions)` is pure:
 * identical inputs produce deep-equal outputs, and nothing outside the arguments is read.
 */
import {
  AUTOMATIC_DOOR_OPERATIONS,
  DEFAULT_ACCEPTED_DOOR_OPERATIONS,
  ENTRANCE_REQUIREMENTS,
  FACILITY_REQUIREMENTS,
  IMPORTANCE_WEIGHT,
  PLACE_REQUIREMENTS,
  REQUIREMENT_BY_ID,
  ROUTE_CHECKPOINT_TYPES,
  ROUTE_REQUIREMENTS,
} from './catalog.js';
import {
  type MeasuredOutcome,
  type MeasurementCandidate,
  PLACE_BUCKET,
  type ResolvedFact,
  ResolvedPlace,
  cmp,
  judgeMeasurements,
  parseTime,
} from './resolve.js';
import type {
  ActiveImportance,
  EngineCheckpoint,
  EvidenceRef,
  FactRef,
  InactiveRequirement,
  NoteCode,
  PlaceFacts,
  Profile,
  ReasonCode,
  RequirementId,
  RequirementResult,
  RequirementState,
  SuitabilityResult,
  SuitabilityStatus,
  Versions,
} from './types.js';

/** What a requirement evaluator returns before importance and ids are attached. */
interface Outcome {
  state: RequirementState;
  reason: ReasonCode;
  checkpointId: string | null;
  facts: FactRef[];
  evidence: EvidenceRef[];
  notes: NoteCode[];
  args: Record<string, string | number>;
}

const outcome = (state: RequirementState, reason: ReasonCode, extra: Partial<Outcome> = {}): Outcome => ({
  state,
  reason,
  checkpointId: null,
  facts: [],
  evidence: [],
  notes: [],
  args: {},
  ...extra,
});

const factRef = (f: ResolvedFact): FactRef => ({ key: f.key, value: f.value, tier: f.tier });
const known = (f: ResolvedFact): boolean => f.state === 'value';

/** Facts and evidence of the given resolved facts that actually exist. */
function support(...facts: ResolvedFact[]): Pick<Outcome, 'facts' | 'evidence' | 'notes'> {
  const present = facts.filter((f) => f.state !== 'none');
  return {
    facts: present.map(factRef),
    evidence: present.flatMap((f) => f.evidence),
    notes: present.flatMap((f) => f.notes),
  };
}

function measurementEvidence(list: readonly MeasurementCandidate[]): EvidenceRef[] {
  return list.map((c) => ({ observationId: c.observationId, measurementId: c.measurementId, observedAt: c.observedAt, tier: c.tier }));
}

/** Rounded for display args only (never for decisions). */
const r1 = (n: number): number => Math.round(n * 10) / 10;

/** Shared measurement → outcome mapping for width/slope/diameter requirements. */
function measuredOutcome(
  m: MeasuredOutcome,
  limit: number,
  passReason: ReasonCode,
  failReason: ReasonCode,
  key: string,
  checkpointId: string | null,
): Outcome {
  const base = (list: readonly MeasurementCandidate[]) => {
    const lead = list[0];
    const args: Record<string, string | number> = { limit };
    if (lead) {
      args.value = r1(lead.value);
      args.uncertainty = r1(lead.uncertainty);
    }
    const notes: NoteCode[] = list.length > 0 && list.every((c) => c.venueDeclared) ? ['VENUE_DECLARED_ONLY'] : [];
    return {
      checkpointId,
      facts: list.map((c) => ({ key, value: r1(c.value), tier: c.tier })),
      evidence: measurementEvidence(list),
      notes,
      args,
    };
  };
  switch (m.kind) {
    case 'pass':
      return outcome('satisfied', passReason, base(m.decisive));
    case 'fail':
      return outcome('not_satisfied', failReason, base(m.decisive));
    case 'conflicting':
      return outcome('conflicting', 'CONFLICTING_MEASUREMENTS', base(m.decisive));
    case 'borderline':
      return outcome('unknown', 'MEASUREMENT_BORDERLINE', base(m.all));
    case 'none':
      return outcome('unknown', m.reason, { checkpointId, args: { limit } });
  }
}

// ── Entrance scope (R01–R05, R13) ────────────────────────────────────────────

function evalEntrance(id: RequirementId, rp: ResolvedPlace, e: EngineCheckpoint, profile: Profile): Outcome {
  const p = profile.parameters;
  const sf = rp.fact(e.id, 'step_free_route');
  const via = rp.fact(e.id, 'step_free_via');
  const count = rp.fact(e.id, 'steps.count');
  const at = { checkpointId: e.id };
  const nameArg = { checkpoint: e.name };

  switch (id) {
    case 'R01': {
      const max = p.maxSteps!;
      if (sf.value === 'yes') return outcome('satisfied', 'STEP_FREE_ROUTE', { ...at, ...support(sf, via), args: { ...nameArg, maxSteps: max } });
      if (known(count) && (count.value as number) <= max)
        return outcome('satisfied', 'STEPS_WITHIN_LIMIT', { ...at, ...support(count, sf), args: { ...nameArg, steps: count.value as number, maxSteps: max } });
      if (sf.state === 'conflicting' || count.state === 'conflicting') return outcome('conflicting', 'CONFLICTING_EVIDENCE', { ...at, ...support(sf, count), args: nameArg });
      if (sf.value === 'no' && known(count))
        return outcome('not_satisfied', 'STEPS_EXCEED_LIMIT', { ...at, ...support(sf, count), args: { ...nameArg, steps: count.value as number, maxSteps: max } });
      // No step-free route means at least one step, which exceeds a limit of 0.
      if (sf.value === 'no' && max === 0) return outcome('not_satisfied', 'STEPS_EXCEED_LIMIT', { ...at, ...support(sf), args: { ...nameArg, maxSteps: max } });
      return unknownFrom([sf, count], at, nameArg);
    }
    case 'R02': {
      const need = p.handrailSides ?? 'any';
      if (sf.value === 'yes') return outcome('not_applicable', 'NO_STEPS_ON_ROUTE', { ...at, ...support(sf), args: nameArg });
      if (known(count) && count.value === 0) return outcome('not_applicable', 'NO_STEPS_ON_ROUTE', { ...at, ...support(count), args: nameArg });
      const hs = rp.fact(e.id, 'handrail.sides');
      const stepsKnown = sf.value === 'no' || (known(count) && (count.value as number) > 0);
      if (hs.state === 'conflicting') return outcome('conflicting', 'CONFLICTING_EVIDENCE', { ...at, ...support(hs), args: nameArg });
      if (known(hs)) {
        const v = hs.value as string;
        const ok = v === 'both' || (need === 'any' && (v === 'one' || v === 'at_least_one'));
        if (ok) return outcome('satisfied', 'HANDRAIL_OK', { ...at, ...support(hs, count), args: nameArg });
        if (v === 'at_least_one') return outcome('unknown', 'DEPENDS_ON_UNKNOWN', { ...at, ...support(hs), args: nameArg });
        if (!stepsKnown) return outcome('unknown', 'DEPENDS_ON_UNKNOWN', { ...at, ...support(hs), args: nameArg });
        return outcome('not_satisfied', v === 'none' ? 'HANDRAIL_MISSING' : 'HANDRAIL_ONE_SIDE_ONLY', { ...at, ...support(hs, count), args: nameArg });
      }
      return unknownFrom([hs], at, nameArg);
    }
    case 'R03': {
      const limit = p.maxRampSlopePercent!;
      const ramp = rp.fact(e.id, 'ramp.present');
      // The route used has no ramp: entry is via steps, or step-free by level/lift/elevator.
      if (sf.value === 'no') return outcome('not_applicable', 'NO_RAMP_ON_ROUTE', { ...at, ...support(sf), args: nameArg });
      if (known(via) && via.value !== 'ramp') return outcome('not_applicable', 'NO_RAMP_ON_ROUTE', { ...at, ...support(via), args: nameArg });
      const hasRamp = via.value === 'ramp' || ramp.value === true;
      if (!hasRamp) return unknownFrom([sf, via, ramp], at, nameArg);
      const m = judgeMeasurements(rp.measurementSet(e.id, 'ramp.slope_percent'), limit, 'at_most');
      const o = measuredOutcome(m, limit, 'MEASURED_WITHIN_LIMIT', 'RAMP_TOO_STEEP', 'ramp.slope_percent', e.id);
      o.args = { ...o.args, ...nameArg };
      if (o.facts.length === 0) Object.assign(o, { ...support(ramp, via), checkpointId: e.id, notes: o.notes });
      return o;
    }
    case 'R04': {
      const op = rp.fact(e.id, 'door.operation');
      if (op.value === 'no_door') return outcome('not_applicable', 'NO_DOOR', { ...at, ...support(op), args: nameArg });
      const w = p.aidClearWidthCm!;
      const m = judgeMeasurements(rp.measurementSet(e.id, 'door.clear_width_cm'), w, 'at_least');
      const o = measuredOutcome(m, w, 'MEASURED_WITHIN_LIMIT', 'WIDTH_BELOW_MINIMUM', 'door.clear_width_cm', e.id);
      o.args = { ...o.args, ...nameArg };
      if (m.kind === 'none' && m.reason === 'NO_MEASUREMENT' && !known(op)) o.reason = 'NO_EVIDENCE';
      return o;
    }
    case 'R05': {
      const op = rp.fact(e.id, 'door.operation');
      const accepted = p.acceptedEntryDoorOperations ?? DEFAULT_ACCEPTED_DOOR_OPERATIONS;
      if (op.state === 'conflicting') return outcome('conflicting', 'CONFLICTING_EVIDENCE', { ...at, ...support(op), args: nameArg });
      if (known(op)) {
        const ok = accepted.includes(op.value as string);
        return outcome(ok ? 'satisfied' : 'not_satisfied', ok ? 'DOOR_OPERATION_ACCEPTED' : 'DOOR_OPERATION_NOT_ACCEPTED', {
          ...at, ...support(op), args: { ...nameArg, operation: op.value as string },
        });
      }
      return unknownFrom([op], at, nameArg);
    }
    case 'R13': {
      const op = rp.fact(e.id, 'door.operation');
      if (op.value === 'no_door') return outcome('not_applicable', 'NO_DOOR', { ...at, ...support(op), args: nameArg });
      if (op.state === 'conflicting') return outcome('conflicting', 'CONFLICTING_EVIDENCE', { ...at, ...support(op), args: nameArg });
      if (known(op)) {
        const ok = (AUTOMATIC_DOOR_OPERATIONS as readonly string[]).includes(op.value as string);
        return outcome(ok ? 'satisfied' : 'not_satisfied', ok ? 'DOOR_OPERATION_ACCEPTED' : 'DOOR_OPERATION_NOT_ACCEPTED', {
          ...at, ...support(op), args: { ...nameArg, operation: op.value as string },
        });
      }
      return unknownFrom([op], at, nameArg);
    }
    default:
      throw new Error(`${id} is not an entrance requirement`);
  }
}

/** Unknown with the most specific reason the facts allow. */
function unknownFrom(facts: ResolvedFact[], at: { checkpointId: string | null }, args: Record<string, string | number>): Outcome {
  const present = facts.filter((f) => f.state !== 'none');
  if (present.length > 0 && present.every((f) => f.state === 'stale')) return outcome('unknown', 'EVIDENCE_STALE', { ...at, args });
  if (present.some((f) => f.state === 'value')) return outcome('unknown', 'DEPENDS_ON_UNKNOWN', { ...at, ...support(...present), args });
  if (present.some((f) => f.state === 'stale')) return outcome('unknown', 'EVIDENCE_STALE', { ...at, args });
  return outcome('unknown', 'NO_EVIDENCE', { ...at, args });
}

// ── Route scope (R09, R10, R12) ──────────────────────────────────────────────

function evalRoute(id: RequirementId, rp: ResolvedPlace, routeCps: EngineCheckpoint[], chosenEntrance: string | null, profile: Profile): Outcome {
  if (id === 'R10') {
    // Obstructions anywhere on the main route (route checkpoints, the chosen entrance, place level).
    const routeBuckets = new Set([...routeCps.map((c) => c.id), PLACE_BUCKET, ...(chosenEntrance ? [chosenEntrance] : [])]);
    const active = rp.obstructions.filter((o) => routeBuckets.has(o.bucket));
    if (active.length > 0) {
      const first = active[0]!;
      return outcome('not_satisfied', 'OBSTRUCTION_REPORTED', {
        checkpointId: first.bucket === PLACE_BUCKET ? null : first.bucket,
        facts: active.map((o) => ({ key: 'obstruction.active', value: true, tier: o.tier })),
        evidence: active.map((o) => ({ observationId: o.observationId, measurementId: null, observedAt: o.observedAt, tier: o.tier })),
      });
    }
    const checks = rp.routeChecks.filter((c) => routeBuckets.has(c.bucket));
    if (checks.length > 0) {
      const newest = [...checks].sort((a, b) => parseTime(b.observedAt) - parseTime(a.observedAt) || cmp(a.observationId, b.observationId))[0]!;
      return outcome('satisfied', 'ROUTE_RECENTLY_CHECKED', {
        checkpointId: newest.bucket === PLACE_BUCKET ? null : newest.bucket,
        facts: [{ key: 'route.clear_confirmed_at', value: newest.observedAt, tier: newest.tier }],
        evidence: [{ observationId: newest.observationId, measurementId: null, observedAt: newest.observedAt, tier: newest.tier }],
        args: { checkedAt: newest.observedAt },
      });
    }
    return outcome('unknown', 'NO_RECENT_CHECK');
  }

  if (routeCps.length === 0) return outcome('unknown', 'NO_ROUTE_DATA');
  const per = routeCps.map((c): Outcome => {
    if (id === 'R09') {
      const w = profile.parameters.aidClearWidthCm!;
      const o = measuredOutcome(judgeMeasurements(rp.measurementSet(c.id, 'passage.clear_width_cm'), w, 'at_least'), w, 'MEASURED_WITHIN_LIMIT', 'WIDTH_BELOW_MINIMUM', 'passage.clear_width_cm', c.id);
      o.args = { ...o.args, checkpoint: c.name };
      return o;
    }
    // R12 surfaces
    const s = rp.fact(c.id, 'surface.condition');
    const at = { checkpointId: c.id };
    if (s.state === 'conflicting') return outcome('conflicting', 'CONFLICTING_EVIDENCE', { ...at, ...support(s), args: { checkpoint: c.name } });
    if (known(s)) {
      const ok = s.value === 'firm_even';
      return outcome(ok ? 'satisfied' : 'not_satisfied', ok ? 'SURFACE_CONFIRMED' : 'SURFACE_ISSUE_REPORTED', { ...at, ...support(s), args: { checkpoint: c.name, condition: s.value as string } });
    }
    return unknownFrom([s], at, { checkpoint: c.name });
  });
  return worstOfRoute(per);
}

/** Route rule (08 §7.2): any fail → fail; else any conflict → conflict; else any gap → unknown; else satisfied. */
function worstOfRoute(per: Outcome[]): Outcome {
  const fail = per.find((o) => o.state === 'not_satisfied');
  if (fail) return fail;
  const conflict = per.find((o) => o.state === 'conflicting');
  if (conflict) return conflict;
  const gaps = per.filter((o) => o.state === 'unknown');
  if (gaps.length > 0) {
    const g = gaps[0]!;
    const reason: ReasonCode = gaps.length === per.length && gaps.every((x) => x.reason === g.reason) && g.reason !== 'NO_EVIDENCE' && g.reason !== 'NO_MEASUREMENT'
      ? g.reason
      : g.reason === 'MEASUREMENT_BORDERLINE' || g.reason === 'EVIDENCE_STALE'
        ? g.reason
        : 'PARTIAL_ROUTE_COVERAGE';
    return { ...g, reason, facts: per.flatMap((o) => o.facts), evidence: per.flatMap((o) => o.evidence) };
  }
  const ok = per.filter((o) => o.state === 'satisfied');
  const lead = ok[0]!;
  return { ...lead, checkpointId: per.length === 1 ? lead.checkpointId : null, facts: ok.flatMap((o) => o.facts), evidence: ok.flatMap((o) => o.evidence), notes: [...new Set(ok.flatMap((o) => o.notes))] };
}

// ── Facility scope (R07, R08, R11, R14) and place scope (R06) ────────────────

function evalFacility(id: RequirementId, rp: ResolvedPlace, profile: Profile, r07: Outcome | null, names: Map<string, string>): Outcome {
  const cpId = (bucket: string) => (bucket === PLACE_BUCKET ? null : bucket);
  const nameOf = (bucket: string) => names.get(bucket) ?? '';
  if (id === 'R07' || id === 'R11') {
    const presentKey = id === 'R07' ? 'restroom.accessible_designated' : 'seating.present';
    const absentKey = id === 'R07' ? 'place.accessible_restroom_absent' : 'place.seating_absent';
    const present = rp.bucketsWith(presentKey, true);
    const absent = rp.fact(PLACE_BUCKET, absentKey);
    const presentFacts = present.map((b) => rp.fact(b, presentKey));
    if (present.length > 0 && absent.value === true)
      return outcome('conflicting', 'CONFLICTING_EVIDENCE', support(...presentFacts, absent));
    if (present.length > 0)
      return outcome('satisfied', 'FACILITY_CONFIRMED', { checkpointId: cpId(present[0]!), ...support(...presentFacts), args: { checkpoint: nameOf(present[0]!) } });
    if (absent.value === true) return outcome('not_satisfied', 'FACILITY_CONFIRMED_ABSENT', support(absent));
    const others = rp.bucketsWithAny(presentKey).map((b) => rp.fact(b, presentKey));
    if (others.some((f) => f.state === 'conflicting') || absent.state === 'conflicting')
      return outcome('conflicting', 'CONFLICTING_EVIDENCE', support(...others, absent));
    return unknownFrom([...others, absent], { checkpointId: null }, {});
  }

  // R08 door width / R14 turning space in accessible restrooms
  if (r07 && r07.state === 'not_satisfied') return outcome('not_applicable', 'DEPENDS_ON_ABSENT_FACILITY');
  const facilities = rp.bucketsWith('restroom.accessible_designated', true);
  if (facilities.length === 0) return outcome('unknown', 'DEPENDS_ON_UNKNOWN');
  const isR08 = id === 'R08';
  const key = isR08 ? 'door.clear_width_cm' : 'restroom.turning_diameter_cm';
  const limit = isR08 ? profile.parameters.aidClearWidthCm! : profile.parameters.turningDiameterCm!;
  const per = facilities.map((b) => {
    const o = measuredOutcome(judgeMeasurements(rp.measurementSet(b, key), limit, 'at_least'), limit, 'MEASURED_WITHIN_LIMIT', 'WIDTH_BELOW_MINIMUM', key, cpId(b));
    o.args = { ...o.args, checkpoint: nameOf(b) };
    return o;
  });
  // Facility rule (08 §7.2): any satisfies → satisfied; all fail → not satisfied; otherwise unknown/conflicting.
  const pass = per.find((o) => o.state === 'satisfied');
  if (pass) return pass;
  if (per.every((o) => o.state === 'not_satisfied')) {
    return { ...per[0]!, facts: per.flatMap((o) => o.facts), evidence: per.flatMap((o) => o.evidence) };
  }
  const conflict = per.find((o) => o.state === 'conflicting');
  if (conflict) return conflict;
  const gap = per.find((o) => o.state === 'unknown')!;
  const notes: NoteCode[] = per.some((o) => o.reason === 'NO_MEASUREMENT') ? ['DESIGNATED_NOT_MEASURED'] : [];
  return { ...gap, notes: [...gap.notes, ...notes] };
}

function evalPlace(rp: ResolvedPlace, names: Map<string, string>): Outcome {
  const levels = rp.fact(PLACE_BUCKET, 'place.level_count');
  if (levels.value === 1) return outcome('not_applicable', 'SINGLE_LEVEL', support(levels));
  const multi = known(levels) && (levels.value as number) > 1;
  const elevators = [...new Set([...rp.bucketsWith('elevator.present', true), ...rp.bucketsWithAny('elevator.status')])].sort(cmp);
  const statuses = elevators.map((b) => ({ b, f: rp.fact(b, 'elevator.status') }));
  const operational = statuses.find((s) => s.f.value === 'operational');
  if (operational) {
    return outcome('satisfied', 'ELEVATOR_IN_SERVICE', {
      checkpointId: operational.b === PLACE_BUCKET ? null : operational.b,
      ...support(operational.f, rp.fact(operational.b, 'elevator.present'), levels),
      args: { checkpoint: names.get(operational.b) ?? '' },
    });
  }
  if (statuses.some((s) => s.f.state === 'conflicting')) {
    return outcome('conflicting', 'CONFLICTING_EVIDENCE', support(...statuses.map((s) => s.f)));
  }
  const outOfService = statuses.filter((s) => s.f.value === 'out_of_service');
  if (outOfService.length > 0 && outOfService.length === statuses.length) {
    const first = outOfService[0]!;
    if (!multi) return outcome('unknown', 'DEPENDS_ON_UNKNOWN', support(first.f, levels));
    return outcome('not_satisfied', 'ELEVATOR_OUT_OF_SERVICE', {
      checkpointId: first.b === PLACE_BUCKET ? null : first.b,
      ...support(...outOfService.map((s) => s.f), levels),
      args: { checkpoint: names.get(first.b) ?? '' },
    });
  }
  const absent = rp.fact(PLACE_BUCKET, 'place.elevator_absent');
  if (elevators.length === 0 && absent.value === true) {
    if (!multi) return outcome('unknown', 'DEPENDS_ON_UNKNOWN', support(absent, levels));
    return outcome('not_satisfied', 'ELEVATOR_ABSENT', support(absent, levels));
  }
  const statusFacts = statuses.map((s) => s.f);
  if (statusFacts.some((f) => f.state === 'stale')) return outcome('unknown', 'EVIDENCE_STALE', support(levels, ...elevators.map((b) => rp.fact(b, 'elevator.present'))));
  if (elevators.length > 0) return outcome('unknown', 'NO_RECENT_CHECK', support(levels, ...elevators.map((b) => rp.fact(b, 'elevator.present'))));
  return unknownFrom([levels, absent], { checkpointId: null }, {});
}

// ── Profile handling ─────────────────────────────────────────────────────────

function activeSettings(profile: Profile): { active: Map<RequirementId, ActiveImportance>; inactive: InactiveRequirement[] } {
  const active = new Map<RequirementId, ActiveImportance>();
  const inactive: InactiveRequirement[] = [];
  for (const def of Object.values(REQUIREMENT_BY_ID)) {
    const imp = profile.settings[def.id] ?? 'off';
    if (imp === 'off') continue;
    const missing = def.requiredParameters.find((k) => {
      const v = profile.parameters[k];
      return v === null || v === undefined;
    });
    if (missing) inactive.push({ requirementId: def.id, importance: imp, reason: 'PARAMETER_MISSING', parameter: missing });
    else active.set(def.id, imp);
  }
  return { active, inactive };
}

// ── Best entrance, status, coverage ──────────────────────────────────────────

const IMPORTANCE_RANK: Record<ActiveImportance, number> = { critical: 0, important: 1, preferred: 2 };
const STATE_RANK: Record<RequirementState, number> = { not_satisfied: 0, conflicting: 1, unknown: 2, satisfied: 3, not_applicable: 4 };

/** Lexicographic key of 08 §7.2 (lower is better). */
function entranceKey(results: RequirementResult[]): number[] {
  const count = (imp: ActiveImportance, states: RequirementState[]) =>
    results.filter((r) => r.importance === imp && states.includes(r.state)).length;
  return [
    count('critical', ['not_satisfied']),
    count('critical', ['conflicting']),
    count('critical', ['unknown']),
    count('important', ['not_satisfied']),
    count('important', ['unknown', 'conflicting']),
    count('preferred', ['not_satisfied']),
  ];
}

function compareKeys(a: number[], b: number[]): number {
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i]! - b[i]!;
  return 0;
}

export function overallStatus(results: readonly RequirementResult[], hasAnyEligibleEvidence: boolean): SuitabilityStatus {
  if (!hasAnyEligibleEvidence) return 'NO_DATA';
  const critical = results.filter((r) => r.importance === 'critical');
  if (critical.length === 0) return 'NO_MUST_HAVES_SET';
  const c = critical.filter((r) => r.state !== 'not_applicable');
  if (c.some((r) => r.state === 'not_satisfied')) return 'BARRIER';
  if (c.some((r) => r.state === 'unknown' || r.state === 'conflicting')) return 'CANNOT_CONFIRM';
  if (results.some((r) => r.importance === 'important' && r.state === 'not_satisfied')) return 'MEETS_MUST_HAVES_WITH_GAPS';
  return 'MEETS_MUST_HAVES';
}

export function coverage(results: readonly RequirementResult[]): SuitabilityResult['coverage'] {
  const applicable = results.filter((r) => r.state !== 'not_applicable');
  const knownList = applicable.filter((r) => r.state === 'satisfied' || r.state === 'not_satisfied');
  const w = (list: readonly RequirementResult[]) => list.reduce((s, r) => s + IMPORTANCE_WEIGHT[r.importance], 0);
  const denominator = w(applicable);
  return {
    known: knownList.length,
    applicable: applicable.length,
    weighted: denominator === 0 ? null : Math.round((w(knownList) / denominator) * 10_000) / 10_000,
  };
}

/** Internal only (08 §8, ADR-006): never shown as an accessibility score. */
export function preferenceMatch(result: SuitabilityResult): number | null {
  if (result.status !== 'MEETS_MUST_HAVES' && result.status !== 'MEETS_MUST_HAVES_WITH_GAPS') return null;
  const nonCritical = result.results.filter((r) => r.importance !== 'critical' && (r.state === 'satisfied' || r.state === 'not_satisfied'));
  if (nonCritical.length < 2) return null;
  const w = (list: RequirementResult[]) => list.reduce((s, r) => s + IMPORTANCE_WEIGHT[r.importance], 0);
  return w(nonCritical.filter((r) => r.state === 'satisfied')) / w(nonCritical);
}

function finish(id: RequirementId, importance: ActiveImportance, o: Outcome): RequirementResult {
  const evidence = dedupeEvidence(o.evidence);
  return {
    requirementId: id,
    importance,
    state: o.state,
    reason: o.reason,
    checkpointId: o.checkpointId,
    facts: o.facts,
    evidence,
    notes: [...new Set(o.notes)].sort(),
    message: { key: `${id}.${o.reason}`, args: o.args },
  };
}

function dedupeEvidence(list: EvidenceRef[]): EvidenceRef[] {
  const seen = new Set<string>();
  const out: EvidenceRef[] = [];
  for (const e of list) {
    const k = `${e.observationId}|${e.measurementId ?? ''}`;
    if (seen.has(k)) continue;
    seen.add(k);
    out.push(e);
  }
  return out.sort((a, b) => cmp(a.observationId, b.observationId) || cmp(a.measurementId ?? '', b.measurementId ?? ''));
}

function sortResults(results: RequirementResult[]): RequirementResult[] {
  return results.sort(
    (a, b) => IMPORTANCE_RANK[a.importance] - IMPORTANCE_RANK[b.importance] || STATE_RANK[a.state] - STATE_RANK[b.state] || cmp(a.requirementId, b.requirementId),
  );
}

/**
 * 08 §7.5. `asOf` is an RFC 3339 timestamp and is echoed (normalised) in the result.
 * The profile must already be validated (see the contract schema in @accesslens/contracts).
 */
export function evaluate(place: PlaceFacts, profile: Profile, asOf: string, versions: Versions): SuitabilityResult {
  const asOfMs = parseTime(asOf);
  const rp = new ResolvedPlace(place, asOfMs);
  const { active, inactive } = activeSettings(profile);
  const names = new Map(rp.checkpoints.map((c) => [c.id, c.name]));

  // Entrance scope: evaluate every entrance, pick the best by the lexicographic rule.
  const entrances = rp.checkpoints
    .filter((c) => c.type === 'entrance')
    .sort((a, b) => Number(b.isPrimaryEntrance) - Number(a.isPrimaryEntrance) || cmp(a.name, b.name) || cmp(a.id, b.id));
  const entranceIds = ENTRANCE_REQUIREMENTS.filter((id) => active.has(id));
  const perEntrance = entrances.map((e) => ({
    e,
    results: entranceIds.map((id) => finish(id, active.get(id)!, evalEntrance(id, rp, e, profile))),
  }));
  let best = perEntrance[0] ?? null;
  for (const cand of perEntrance.slice(1)) {
    if (compareKeys(entranceKey(cand.results), entranceKey(best!.results)) < 0) best = cand;
  }
  const entranceResults = best
    ? best.results
    : entranceIds.map((id) => finish(id, active.get(id)!, outcome('unknown', 'NO_EVIDENCE')));

  const routeCps = rp.checkpoints
    .filter((c) => c.onMainRoute && ROUTE_CHECKPOINT_TYPES.includes(c.type))
    .sort((a, b) => cmp(a.name, b.name) || cmp(a.id, b.id));
  const routeResults = ROUTE_REQUIREMENTS.filter((id) => active.has(id)).map((id) =>
    finish(id, active.get(id)!, evalRoute(id, rp, routeCps, best?.e.id ?? null, profile)),
  );

  // R08/R14 depend on R07's facts even when R07 itself is off.
  const r07 = evalFacility('R07', rp, profile, null, names);
  const facilityResults = FACILITY_REQUIREMENTS.filter((id) => active.has(id)).map((id) =>
    finish(id, active.get(id)!, id === 'R07' ? r07 : evalFacility(id, rp, profile, r07, names)),
  );
  const placeResults = PLACE_REQUIREMENTS.filter((id) => active.has(id)).map((id) => finish(id, active.get(id)!, evalPlace(rp, names)));

  const results = sortResults([...entranceResults, ...routeResults, ...facilityResults, ...placeResults]);
  const otherEntrances = perEntrance
    .filter((x) => x !== best)
    .map((x) => ({
      checkpointId: x.e.id,
      name: x.e.name,
      failing: x.results.filter((r) => r.state === 'not_satisfied').map((r) => r.requirementId).sort(),
    }));

  return {
    placeId: place.placeId,
    isFixture: place.isFixture,
    status: overallStatus(results, rp.hasAnyEligibleEvidence),
    engineVersion: versions.engineVersion,
    catalogVersion: versions.catalogVersion,
    asOf: new Date(asOfMs).toISOString(),
    chosenEntrance: best ? { checkpointId: best.e.id, name: best.e.name } : null,
    coverage: coverage(results),
    results,
    otherEntrances,
    inactiveRequirements: inactive.sort((a, b) => cmp(a.requirementId, b.requirementId)),
  };
}
