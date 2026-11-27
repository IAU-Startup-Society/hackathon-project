/**
 * AccessPath routing decisions (docs/indoor-platform/06 §3). Synthetic graphs only — no real venue data.
 */
import { describe, expect, it } from 'vitest';
import {
  type EngineMeasurement,
  type EngineObservation,
  type Profile,
  type RouteEdge,
  type RouteGraphInput,
  type RouteNode,
  type RouteReportInput,
  edgeBucket,
  planRoute,
  profileFromTemplate,
} from '../src/index.js';

const AS_OF = '2026-11-28T12:00:00.000Z';
const OBSERVED = '2026-11-20T10:00:00.000Z';

const wheelchair = (width: number | null = 80): Profile => {
  const p = profileFromTemplate('manual_wheelchair')!;
  return { ...p, parameters: { ...p.parameters, aidClearWidthCm: width } };
};
const none = (): Profile => profileFromTemplate('custom')!;

const node = (id: string, type = 'corridor', floorLevel: number | null = 0): RouteNode => ({ id, type, name: id, floorId: floorLevel === null ? null : `f${floorLevel}`, floorLevel });
const edge = (id: string, fromId: string, toId: string, mode: string, extra: Partial<RouteEdge> = {}): RouteEdge => ({ id, fromId, toId, mode, bidirectional: true, lengthM: null, ...extra });

let seq = 0;
function obs(bucket: string, featureType: string, attributes: Record<string, unknown> = {}, measurements: Partial<EngineMeasurement>[] = []): EngineObservation {
  seq += 1;
  const id = `00000000-0000-4000-8000-${String(seq).padStart(12, '0')}`;
  return {
    id,
    checkpointId: bucket,
    featureType,
    attributes,
    origin: 'manual',
    reviewState: 'confirmed',
    publicationState: 'published',
    temporalClass: featureType === 'obstruction' ? 'temporary' : 'structural',
    verificationLevel: 'contributor_confirmed',
    observedAt: OBSERVED,
    validUntil: null,
    supersededBy: null,
    measurements: measurements.map((m, i) => ({
      id: `${id.slice(0, -2)}${String(i).padStart(2, '0')}m`.slice(0, 36),
      quantity: 'clear_width',
      value: 90,
      unit: 'cm',
      method: 'tape_measure',
      uncertainty: null,
      measuredAt: OBSERVED,
      ...m,
    })),
    verifications: [],
  };
}
const width = (bucket: string, cm: number, featureType = 'door') => obs(bucket, featureType, {}, [{ quantity: 'clear_width', value: cm, unit: 'cm' }]);

/**
 * Two floors. Entrance E (0) — corridor C (0) — stairs S down to D (−1); and C — elevator L0 (0) —
 * elevator L1 (−1) — D. Destination R (−1) behind D.
 */
function twoFloors(extraObs: EngineObservation[] = [], reports: RouteReportInput[] = []): RouteGraphInput {
  return {
    nodes: [node('E', 'entrance'), node('C'), node('L0', 'elevator'), node('L1', 'elevator', -1), node('D', 'corridor', -1), node('R', 'room', -1)],
    edges: [
      edge('e1', 'E', 'C', 'walkway'),
      edge('e2', 'C', 'D', 'stairs'),
      edge('e3', 'C', 'L0', 'walkway'),
      edge('e4', 'L0', 'L1', 'elevator'),
      edge('e5', 'L1', 'D', 'walkway'),
      edge('e6', 'D', 'R', 'door'),
    ],
    observations: extraObs,
    reports,
  };
}
const measuredWidths = () => ['e1', 'e3', 'e4', 'e5', 'e6'].map((e) => width(edgeBucket(e), 95));

const path = (r: ReturnType<typeof planRoute>) => r.route?.steps.map((s) => s.checkpointId) ?? null;

describe('AccessPath — step-free profiles', () => {
  it('a step-free profile never uses stairs and takes the longer elevator route', () => {
    const r = planRoute(twoFloors(measuredWidths()), { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(r.status).toBe('verified_route');
    expect(path(r)).toEqual(['E', 'C', 'L0', 'L1', 'D', 'R']);
    expect(r.route!.steps.some((s) => s.via?.mode === 'stairs')).toBe(false);
    expect(r.route!.floorChanges).toBe(1);
  });

  it('a profile without constraints takes the shorter stairs route', () => {
    const r = planRoute(twoFloors(), { fromId: 'E', toId: 'R', profile: none(), asOf: AS_OF });
    expect(r.status).toBe('verified_route');
    expect(path(r)).toEqual(['E', 'C', 'D', 'R']);
  });

  it('stairs-only connection gives no compatible route, with the stairs as the blocker', () => {
    const g: RouteGraphInput = { nodes: [node('A'), node('B', 'room', -1)], edges: [edge('s', 'A', 'B', 'stairs')], observations: [], reports: [] };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: wheelchair(), asOf: AS_OF });
    expect(r.status).toBe('no_compatible_route');
    expect(r.route).toBeNull();
    expect(r.blockedPath).toEqual(['A', 'B']);
    expect(r.blockers.map((b) => b.reason)).toEqual(['STAIRS_NOT_STEP_FREE']);
  });

  it('a step limit of 2 allows a measured 1-step stair and excludes a 6-step one', () => {
    const p = { ...wheelchair(null), parameters: { ...wheelchair(null).parameters, maxSteps: 2 } };
    const g = (n: number): RouteGraphInput => ({
      nodes: [node('A'), node('B')],
      edges: [edge('s', 'A', 'B', 'stairs')],
      observations: [obs(edgeBucket('s'), 'stairs', { visibleStepCount: n })],
      reports: [],
    });
    expect(planRoute(g(1), { fromId: 'A', toId: 'B', profile: p, asOf: AS_OF }).status).toBe('verified_route');
    const six = planRoute(g(6), { fromId: 'A', toId: 'B', profile: p, asOf: AS_OF });
    expect(six.status).toBe('no_compatible_route');
    expect(six.blockers[0]).toMatchObject({ reason: 'STEPS_EXCEED_LIMIT', value: 6, limit: 2 });
  });

  it('an unknown step count with a non-zero limit is unknown, not approved', () => {
    const p = { ...wheelchair(null), parameters: { ...wheelchair(null).parameters, maxSteps: 3 } };
    const g: RouteGraphInput = { nodes: [node('A'), node('B')], edges: [edge('s', 'A', 'B', 'stairs')], observations: [], reports: [] };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: p, asOf: AS_OF });
    expect(r.status).toBe('route_with_unknowns');
    expect(r.route!.kind).toBe('with_unknowns');
    expect(r.route!.steps[1]!.assessments.map((x) => x.reason)).toContain('STEP_COUNT_UNKNOWN');
  });

  it('an escalator is never step-free', () => {
    const g: RouteGraphInput = { nodes: [node('A'), node('B', 'corridor', 1)], edges: [edge('x', 'A', 'B', 'escalator')], observations: [], reports: [] };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: wheelchair(null), asOf: AS_OF });
    expect(r.status).toBe('no_compatible_route');
    expect(r.blockers[0]!.reason).toBe('ESCALATOR_NOT_STEP_FREE');
  });

  it('a start entrance recorded as not step-free blocks a step-free trip from it', () => {
    const g = twoFloors([...measuredWidths(), obs('E', 'entrance', { stepFreeRoute: 'no' })]);
    const r = planRoute(g, { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(r.status).toBe('no_compatible_route');
    expect(r.blockers.map((b) => b.reason)).toContain('ENTRANCE_NOT_STEP_FREE');
  });
});

describe('AccessPath — widths and missing data', () => {
  it('missing widths cannot be silently approved: the route has unknowns', () => {
    const r = planRoute(twoFloors(), { fromId: 'E', toId: 'R', profile: wheelchair(80), asOf: AS_OF });
    expect(r.status).toBe('route_with_unknowns');
    expect(r.route!.unknownCount).toBeGreaterThan(0);
    const reasons = r.route!.steps.flatMap((s) => s.assessments.map((x) => x.reason));
    expect(reasons).toContain('WIDTH_UNKNOWN');
  });

  it('a measured door narrower than the aid is excluded when width is critical', () => {
    const g: RouteGraphInput = {
      nodes: [node('A'), node('B'), node('M')],
      edges: [edge('narrow', 'A', 'B', 'door'), edge('a1', 'A', 'M', 'walkway'), edge('a2', 'M', 'B', 'walkway')],
      observations: [width(edgeBucket('narrow'), 70), width(edgeBucket('a1'), 120, 'passage'), width(edgeBucket('a2'), 120, 'passage')],
      reports: [],
    };
    const p = wheelchair(80);
    const critical: Profile = { ...p, settings: { ...p.settings, R09: 'critical' } };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: critical, asOf: AS_OF });
    expect(r.status).toBe('verified_route');
    expect(path(r)).toEqual(['A', 'M', 'B']);
  });

  it('a narrow passage that is only "important" is a listed mismatch, not a silent pass', () => {
    const g: RouteGraphInput = {
      nodes: [node('A'), node('B')],
      edges: [edge('n', 'A', 'B', 'walkway')],
      observations: [width(edgeBucket('n'), 70, 'passage')],
      reports: [],
    };
    // Template: R09 important, R04 critical → R04 wins (critical); make R04 off to test the important case.
    const p = wheelchair(80);
    const important: Profile = { ...p, settings: { ...p.settings, R04: 'off', R09: 'important' } };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: important, asOf: AS_OF });
    expect(r.status).toBe('verified_route');
    expect(r.route!.mismatchCount).toBe(1);
    expect(r.route!.steps[1]!.assessments[0]).toMatchObject({ reason: 'WIDTH_BELOW_MINIMUM', state: 'conflict', severity: 'important' });
  });

  it('conflicting width measurements at the same tier are unknown', () => {
    const g: RouteGraphInput = {
      nodes: [node('A'), node('B')],
      edges: [edge('n', 'A', 'B', 'door')],
      observations: [width(edgeBucket('n'), 70), width(edgeBucket('n'), 100)],
      reports: [],
    };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: wheelchair(80), asOf: AS_OF });
    expect(r.status).toBe('route_with_unknowns');
    expect(r.route!.steps[1]!.assessments.find((x) => x.factor === 'clear_width')).toMatchObject({ state: 'unknown', detail: 'CONFLICTING_MEASUREMENTS' });
  });

  it('a connection of unknown mode is never verified', () => {
    const g: RouteGraphInput = { nodes: [node('A'), node('B')], edges: [edge('u', 'A', 'B', 'unknown')], observations: [], reports: [] };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: none(), asOf: AS_OF });
    expect(r.status).toBe('route_with_unknowns');
  });

  it('a verified route is returned separately from a shorter route with unknowns', () => {
    const g: RouteGraphInput = {
      nodes: [node('A'), node('B'), node('M')],
      edges: [edge('short', 'A', 'B', 'walkway'), edge('l1', 'A', 'M', 'walkway'), edge('l2', 'M', 'B', 'walkway')],
      observations: [width(edgeBucket('l1'), 120, 'passage'), width(edgeBucket('l2'), 120, 'passage')],
      reports: [],
    };
    const r = planRoute(g, { fromId: 'A', toId: 'B', profile: wheelchair(80), asOf: AS_OF });
    expect(r.status).toBe('verified_route');
    expect(path(r)).toEqual(['A', 'M', 'B']);
    expect(r.alternative?.kind).toBe('with_unknowns');
    expect(r.alternative?.steps.map((s) => s.checkpointId)).toEqual(['A', 'B']);
  });
});

describe('AccessPath — ramps', () => {
  const rampGraph = (slope: number | null): RouteGraphInput => ({
    nodes: [node('A'), node('B')],
    edges: [edge('r', 'A', 'B', 'ramp')],
    observations: slope === null ? [] : [obs(edgeBucket('r'), 'ramp', {}, [{ quantity: 'slope', value: slope, unit: 'percent', method: 'digital_level' }])],
    reports: [],
  });
  it('a measured ramp within the limit is satisfied; too steep is excluded; unmeasured is unknown', () => {
    const p = wheelchair(null);
    expect(planRoute(rampGraph(5), { fromId: 'A', toId: 'B', profile: p, asOf: AS_OF }).status).toBe('verified_route');
    const steep = planRoute(rampGraph(14), { fromId: 'A', toId: 'B', profile: p, asOf: AS_OF });
    expect(steep.status).toBe('no_compatible_route');
    expect(steep.blockers[0]!.reason).toBe('RAMP_TOO_STEEP');
    const unknown = planRoute(rampGraph(null), { fromId: 'A', toId: 'B', profile: p, asOf: AS_OF });
    expect(unknown.status).toBe('route_with_unknowns');
  });
});

describe('AccessPath — reports and elevators', () => {
  const report = (state: RouteReportInput['state'], extra: Partial<RouteReportInput> = {}): RouteReportInput => ({
    id: 'rep-1', checkpointId: null, connectionId: 'e4', category: 'elevator_out_of_service', state, ...extra,
  });

  it('a confirmed elevator outage removes the only step-free route', () => {
    const r = planRoute(twoFloors(measuredWidths(), [report('confirmed')]), { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(r.status).toBe('no_compatible_route');
    // The explanation uses the shortest mapped path (the stairs), which a step-free profile cannot use.
    expect(r.blockers.map((b) => b.reason)).toEqual(['STAIRS_NOT_STEP_FREE']);
  });

  it('an unconfirmed outage report makes the elevator route unverified, not closed', () => {
    const r = planRoute(twoFloors(measuredWidths(), [report('reported')]), { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(r.status).toBe('route_with_unknowns');
    expect(r.route!.steps.flatMap((s) => s.assessments.map((x) => x.reason))).toContain('REPORT_UNCONFIRMED');
  });

  it('a stale report is unknown: expiry is not proof the problem is resolved', () => {
    const r = planRoute(twoFloors(measuredWidths(), [report('stale')]), { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(r.status).toBe('route_with_unknowns');
    expect(r.route!.steps.flatMap((s) => s.assessments.map((x) => x.reason))).toContain('REPORT_STALE');
  });

  it('a confirmed blocked-path report closes a corridor for everyone, even without a profile', () => {
    const r = planRoute(twoFloors([], [report('confirmed', { connectionId: 'e2', category: 'blocked_path' })]), { fromId: 'E', toId: 'R', profile: none(), asOf: AS_OF });
    expect(r.status).toBe('verified_route');
    expect(path(r)).toEqual(['E', 'C', 'L0', 'L1', 'D', 'R']);
  });

  it('elevator status that nobody confirmed recently is a caveat, and an observed outage blocks', () => {
    const ok = planRoute(twoFloors(measuredWidths()), { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(ok.route!.steps.flatMap((s) => s.assessments.map((x) => x.reason))).toContain('ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED');
    const out = planRoute(twoFloors([...measuredWidths(), obs('L1', 'elevator', { status: 'out_of_service' })]), { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(out.status).toBe('no_compatible_route');
  });
});

describe('AccessPath — graph shape and determinism', () => {
  it('respects one-way connections', () => {
    const g: RouteGraphInput = { nodes: [node('A'), node('B')], edges: [edge('o', 'A', 'B', 'walkway', { bidirectional: false })], observations: [], reports: [] };
    expect(planRoute(g, { fromId: 'A', toId: 'B', profile: none(), asOf: AS_OF }).status).toBe('verified_route');
    expect(planRoute(g, { fromId: 'B', toId: 'A', profile: none(), asOf: AS_OF }).status).toBe('not_connected');
  });

  it('disconnected checkpoints are "not connected", never a guessed route', () => {
    const g: RouteGraphInput = { nodes: [node('A'), node('B'), node('Z')], edges: [edge('ab', 'A', 'B', 'walkway')], observations: [], reports: [] };
    const r = planRoute(g, { fromId: 'A', toId: 'Z', profile: none(), asOf: AS_OF });
    expect(r).toMatchObject({ status: 'not_connected', route: null, blockedPath: null });
  });

  it('reports a length only when every connection on the route has one', () => {
    const g = (l2: number | null): RouteGraphInput => ({
      nodes: [node('A'), node('B'), node('C')],
      edges: [edge('1', 'A', 'B', 'walkway', { lengthM: 12 }), edge('2', 'B', 'C', 'walkway', { lengthM: l2 })],
      observations: [], reports: [],
    });
    expect(planRoute(g(8.5), { fromId: 'A', toId: 'C', profile: none(), asOf: AS_OF }).route!.lengthM).toBe(20.5);
    expect(planRoute(g(null), { fromId: 'A', toId: 'C', profile: none(), asOf: AS_OF }).route!.lengthM).toBeNull();
  });

  it('gives the same result regardless of input order', () => {
    const g = twoFloors(measuredWidths());
    const shuffled: RouteGraphInput = { ...g, nodes: [...g.nodes].reverse(), edges: [...g.edges].reverse(), observations: [...g.observations].reverse() };
    const q = { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF };
    expect(planRoute(shuffled, q)).toEqual(planRoute(g, q));
  });

  it('breaks ties between equal routes by id', () => {
    const g: RouteGraphInput = {
      nodes: [node('A'), node('X'), node('Y'), node('B')],
      edges: [edge('ay', 'A', 'Y', 'walkway'), edge('yb', 'Y', 'B', 'walkway'), edge('ax', 'A', 'X', 'walkway'), edge('xb', 'X', 'B', 'walkway')],
      observations: [], reports: [],
    };
    expect(path(planRoute(g, { fromId: 'A', toId: 'B', profile: none(), asOf: AS_OF }))).toEqual(['A', 'X', 'B']);
  });

  it('ignores unpublished or unreviewed evidence', () => {
    const unreviewed = { ...width(edgeBucket('n'), 120, 'passage'), reviewState: 'suggested' };
    const g: RouteGraphInput = { nodes: [node('A'), node('B')], edges: [edge('n', 'A', 'B', 'walkway')], observations: [unreviewed], reports: [] };
    expect(planRoute(g, { fromId: 'A', toId: 'B', profile: wheelchair(80), asOf: AS_OF }).status).toBe('route_with_unknowns');
  });

  it('a profile change changes the route on the same graph', () => {
    const g = twoFloors(measuredWidths());
    const a = planRoute(g, { fromId: 'E', toId: 'R', profile: none(), asOf: AS_OF });
    const b = planRoute(g, { fromId: 'E', toId: 'R', profile: wheelchair(), asOf: AS_OF });
    expect(path(a)).not.toEqual(path(b));
  });
});
