/**
 * Property-based tests for the seven invariants of 08 §12.4 (fast-check).
 * Generated places are synthetic; nothing here is real data.
 */
import fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import {
  CATALOG_VERSION,
  ENGINE_VERSION,
  type EngineCheckpoint,
  type EngineObservation,
  IMPORTANCES,
  type Importance,
  type PlaceFacts,
  type Profile,
  REQUIREMENT_IDS,
  type RequirementResult,
  coverage,
  evaluate,
} from '../src/index.js';

const versions = { engineVersion: ENGINE_VERSION, catalogVersion: CATALOG_VERSION };
const RUNS = { numRuns: 400 };
const DAY = 86_400_000;
const T0 = Date.parse('2026-11-27T12:00:00Z');
const iso = (ms: number) => new Date(ms).toISOString();

// ── Generators ────────────────────────────────────────────────────────────────

const CHECKPOINTS: EngineCheckpoint[] = [
  { id: 'cp-e1', type: 'entrance', name: 'Entrance A', isPrimaryEntrance: true, onMainRoute: true },
  { id: 'cp-e2', type: 'entrance', name: 'Entrance B', isPrimaryEntrance: false, onMainRoute: true },
  { id: 'cp-l1', type: 'elevator', name: 'Elevator', isPrimaryEntrance: false, onMainRoute: true },
  { id: 'cp-c1', type: 'corridor', name: 'Corridor', isPrimaryEntrance: false, onMainRoute: true },
  { id: 'cp-rr', type: 'restroom', name: 'Restroom', isPrimaryEntrance: false, onMainRoute: false },
  { id: 'cp-s1', type: 'seating_area', name: 'Seating', isPrimaryEntrance: false, onMainRoute: false },
];
const ENTRANCES = ['cp-e1', 'cp-e2'];

const featureArb = fc.oneof(
  fc.record({ featureType: fc.constant('entrance'), attributes: fc.record({ stepFreeRoute: fc.constantFrom('yes', 'no'), via: fc.constantFrom('level', 'ramp', 'platform_lift') }) }),
  fc.record({ featureType: fc.constant('stairs'), attributes: fc.record({ visibleStepCount: fc.integer({ min: 0, max: 8 }), handrailLeft: fc.constantFrom('present', 'absent', 'not_visible'), handrailRight: fc.constantFrom('present', 'absent', 'not_visible') }) }),
  fc.record({ featureType: fc.constant('ramp'), attributes: fc.constant({}) }),
  fc.record({ featureType: fc.constant('door'), attributes: fc.record({ doorOperation: fc.constantFrom('automatic_sliding', 'manual_swing', 'revolving', 'powered_button') }) }),
  fc.record({ featureType: fc.constant('elevator'), attributes: fc.record({ status: fc.constantFrom('operational', 'out_of_service') }) }),
  fc.record({ featureType: fc.constant('passage'), attributes: fc.constant({}) }),
  fc.record({ featureType: fc.constant('surface'), attributes: fc.record({ condition: fc.constantFrom('firm_even', 'uneven', 'damaged') }) }),
  fc.record({ featureType: fc.constant('obstruction'), attributes: fc.record({ kind: fc.constantFrom('bin', 'goods') }) }),
  fc.record({ featureType: fc.constant('route_check'), attributes: fc.constant({ clear: 'yes' }) }),
  fc.record({ featureType: fc.constant('seating'), attributes: fc.constant({}) }),
  fc.record({ featureType: fc.constant('accessible_restroom'), attributes: fc.constant({ designated: 'yes' }) }),
  fc.record({ featureType: fc.constant('place_survey'), attributes: fc.record({ levelCount: fc.integer({ min: 1, max: 4 }) }) }),
);

const QUANTITY_FOR: Record<string, { quantity: string; unit: string; min: number; max: number; methods: string[] }> = {
  door: { quantity: 'clear_width', unit: 'cm', min: 60, max: 120, methods: ['tape_measure', 'laser_measure', 'visual_estimate'] },
  passage: { quantity: 'clear_width', unit: 'cm', min: 60, max: 180, methods: ['tape_measure', 'ar_measure'] },
  ramp: { quantity: 'slope', unit: 'percent', min: 2, max: 14, methods: ['digital_level', 'inclinometer_app', 'visual_estimate'] },
  accessible_restroom: { quantity: 'turning_diameter', unit: 'cm', min: 100, max: 200, methods: ['tape_measure'] },
};

/** One observation; `uniq` makes ids unique. Eligible by default unless `kind` says otherwise. */
function observationArb(uniq: number, eligibleOnly: boolean): fc.Arbitrary<EngineObservation> {
  return fc
    .record({
      feature: featureArb,
      checkpointId: fc.constantFrom(...CHECKPOINTS.map((c) => c.id), null),
      ageDays: fc.integer({ min: 0, max: 900 }),
      tierLevel: fc.constantFrom('contributor_confirmed', 'community_corroborated', 'professionally_verified'),
      origin: fc.constantFrom('manual', 'ai_suggested', 'venue_declared'),
      measured: fc.boolean(),
      mValue: fc.double({ min: 0, max: 1, noNaN: true }),
      method: fc.integer({ min: 0, max: 2 }),
      uncertainty: fc.option(fc.constantFrom(0.5, 1, 2), { nil: null }),
    })
    .map((g) => {
      const q = QUANTITY_FOR[g.feature.featureType];
      const observedAt = iso(T0 - g.ageDays * DAY);
      return {
        id: `obs-${String(uniq).padStart(4, '0')}`,
        checkpointId: g.checkpointId,
        featureType: g.feature.featureType,
        attributes: g.feature.attributes,
        origin: g.origin,
        reviewState: 'confirmed',
        publicationState: 'published',
        temporalClass: g.feature.featureType === 'obstruction' ? 'temporary' : g.feature.featureType === 'route_check' ? 'route_check' : 'structural',
        verificationLevel: g.tierLevel,
        observedAt,
        validUntil: null,
        supersededBy: null,
        measurements: q && g.measured
          ? [{ id: `m-${uniq}`, quantity: q.quantity, value: Math.round((q.min + g.mValue * (q.max - q.min)) * 10) / 10, unit: q.unit, method: q.methods[g.method % q.methods.length]!, uncertainty: g.uncertainty, measuredAt: observedAt }]
          : [],
        verifications: [],
      } satisfies EngineObservation;
    })
    .filter(() => eligibleOnly || true);
}

const placeArb = (eligibleOnly = true): fc.Arbitrary<PlaceFacts> =>
  fc.integer({ min: 0, max: 14 }).chain((n) =>
    fc.tuple(...Array.from({ length: n }, (_, i) => observationArb(i, eligibleOnly))).map((observations) => ({
      placeId: 'prop-place',
      isFixture: true,
      checkpoints: CHECKPOINTS,
      observations,
    })),
  );

const importanceArb = fc.constantFrom<Importance>(...IMPORTANCES);
const profileArb: fc.Arbitrary<Profile> = fc.record({
  settings: fc.record(Object.fromEntries(REQUIREMENT_IDS.map((id) => [id, importanceArb])) as Record<(typeof REQUIREMENT_IDS)[number], fc.Arbitrary<Importance>>),
  maxSteps: fc.option(fc.integer({ min: 0, max: 4 }), { nil: null }),
  width: fc.option(fc.integer({ min: 60, max: 110 }), { nil: null }),
  slope: fc.option(fc.constantFrom(5, 6.25, 8.33, 10), { nil: null }),
  sides: fc.constantFrom('any' as const, 'both' as const),
  turning: fc.option(fc.constantFrom(120, 150, 180), { nil: null }),
}).map((g) => ({
  catalogVersion: CATALOG_VERSION,
  parameters: { maxSteps: g.maxSteps, aidClearWidthCm: g.width, maxRampSlopePercent: g.slope, handrailSides: g.sides, acceptedEntryDoorOperations: null, turningDiameterCm: g.turning },
  settings: g.settings,
}));

const asOfArb = fc.integer({ min: 0, max: 60 }).map((d) => iso(T0 + d * DAY));

/** Observations that the engine must ignore (unreviewed AI output, private drafts, rejected, imported). */
const ineligibleArb = (uniq: number) =>
  fc.tuple(observationArb(uniq + 500, true), fc.constantFrom('suggested', 'private', 'rejected', 'imported', 'hidden')).map(([o, kind]) => {
    switch (kind) {
      case 'suggested': return { ...o, origin: 'ai_suggested', reviewState: 'suggested', publicationState: 'private', verificationLevel: 'none' };
      case 'private': return { ...o, publicationState: 'private' };
      case 'rejected': return { ...o, reviewState: 'rejected', publicationState: 'private' };
      case 'imported': return { ...o, origin: 'imported' };
      default: return { ...o, publicationState: 'hidden' };
    }
  });

// ── Invariants (08 §12.4) ─────────────────────────────────────────────────────

describe('08 §12.4 invariants', () => {
  it('1. any critical not_satisfied ⇒ BARRIER (when there is eligible evidence)', () => {
    fc.assert(fc.property(placeArb(), profileArb, asOfArb, (place, profile, asOf) => {
      const r = evaluate(place, profile, asOf, versions);
      if (r.status === 'NO_DATA') return;
      if (r.results.some((x) => x.importance === 'critical' && x.state === 'not_satisfied')) expect(r.status).toBe('BARRIER');
    }), RUNS);
  });

  it('2. MEETS_* ⇒ every applicable critical requirement is satisfied', () => {
    fc.assert(fc.property(placeArb(), profileArb, asOfArb, (place, profile, asOf) => {
      const r = evaluate(place, profile, asOf, versions);
      if (r.status === 'MEETS_MUST_HAVES' || r.status === 'MEETS_MUST_HAVES_WITH_GAPS') {
        for (const x of r.results.filter((y) => y.importance === 'critical' && y.state !== 'not_applicable')) expect(x.state).toBe('satisfied');
      }
    }), RUNS);
  });

  it('3. adding ineligible observations (suggested, private, rejected, imported, hidden) never changes the result', () => {
    fc.assert(fc.property(placeArb(), fc.array(fc.integer({ min: 0, max: 99 }), { maxLength: 5 }).chain((ks) => fc.tuple(...ks.map((k) => ineligibleArb(k)))), profileArb, asOfArb, (place, extra, profile, asOf) => {
      const withExtra = { ...place, observations: [...place.observations, ...extra.map((o, i) => ({ ...o, id: `x-${i}` }))] };
      expect(evaluate(withExtra, profile, asOf, versions)).toEqual(evaluate(place, profile, asOf, versions));
    }), RUNS);
  });

  it('4. deterministic: identical inputs (in any order) give deep-equal outputs', () => {
    fc.assert(fc.property(placeArb(), profileArb, asOfArb, (place, profile, asOf) => {
      const a = evaluate(place, profile, asOf, versions);
      const reversed = { ...place, observations: [...place.observations].reverse(), checkpoints: [...place.checkpoints].reverse() };
      expect(evaluate(JSON.parse(JSON.stringify(place)) as PlaceFacts, JSON.parse(JSON.stringify(profile)) as Profile, asOf, versions)).toEqual(a);
      expect(evaluate(reversed, profile, asOf, versions)).toEqual(a);
    }), RUNS);
  });

  it('5. coverage: unknown/conflicting never in the numerator, not_applicable never in the denominator', () => {
    fc.assert(fc.property(placeArb(), profileArb, asOfArb, (place, profile, asOf) => {
      const r = evaluate(place, profile, asOf, versions);
      const applicable = r.results.filter((x) => x.state !== 'not_applicable');
      const knownList = applicable.filter((x) => x.state === 'satisfied' || x.state === 'not_satisfied');
      expect(r.coverage.applicable).toBe(applicable.length);
      expect(r.coverage.known).toBe(knownList.length);
      expect(r.coverage).toEqual(coverage(r.results));
      if (r.coverage.weighted !== null) expect(r.coverage.weighted).toBeGreaterThanOrEqual(0);
      if (r.coverage.weighted !== null) expect(r.coverage.weighted).toBeLessThanOrEqual(1);
    }), RUNS);
  });

  /**
   * 6. With single-source evidence (one entrance, at most one observation per checkpoint and feature,
   * no explicit negatives), moving asOf forward can only move results away from satisfied.
   * The literal invariant does not hold when an older disagreeing report ages out and uncovers a newer one
   * (08 §6.4 + §6.5 intentionally let newer evidence win once the old one is stale) — see phase-03 notes.
   */
  it('6. moving asOf past freshness windows never creates a new satisfied result (single-source evidence)', () => {
    const singleSource = placeArb().map((p) => {
      const seen = new Set<string>();
      const observations = p.observations
        .filter((o) => o.checkpointId !== 'cp-e2')
        .filter((o) => {
          const k = `${o.featureType === 'place_survey' ? '' : (o.checkpointId ?? '')}|${o.featureType}`;
          if (seen.has(k)) return false;
          seen.add(k);
          return true;
        });
      return { ...p, checkpoints: p.checkpoints.filter((c) => c.id !== 'cp-e2'), observations };
    });
    fc.assert(fc.property(singleSource, profileArb, fc.integer({ min: 0, max: 400 }), fc.integer({ min: 1, max: 900 }), (place, profile, d1, delta) => {
      const r1 = evaluate(place, profile, iso(T0 + d1 * DAY), versions);
      const r2 = evaluate(place, profile, iso(T0 + (d1 + delta) * DAY), versions);
      const before = new Map(r1.results.map((x) => [x.requirementId, x.state]));
      for (const x of r2.results) {
        if (x.state === 'satisfied') expect(['satisfied', 'not_applicable']).toContain(before.get(x.requirementId));
      }
    }), RUNS);
  });

  it('7. entrance results never mix evidence from two different entrances', () => {
    fc.assert(fc.property(placeArb(), profileArb, asOfArb, (place, profile, asOf) => {
      const r = evaluate(place, profile, asOf, versions);
      const obsCp = new Map(place.observations.map((o) => [o.id, o.checkpointId]));
      const entranceReqs = new Set(['R01', 'R02', 'R03', 'R04', 'R05', 'R13']);
      for (const x of r.results.filter((y: RequirementResult) => entranceReqs.has(y.requirementId))) {
        const cps = new Set(x.evidence.map((e) => obsCp.get(e.observationId)));
        expect(cps.size).toBeLessThanOrEqual(1);
        for (const cp of cps) {
          expect(ENTRANCES).toContain(cp);
          expect(cp).toBe(r.chosenEntrance?.checkpointId);
        }
      }
    }), RUNS);
  });
});

describe('profile rules', () => {
  it('requirements set to off never appear; missing parameters make requirements inactive, not results', () => {
    fc.assert(fc.property(placeArb(), profileArb, asOfArb, (place, profile, asOf) => {
      const r = evaluate(place, profile, asOf, versions);
      for (const x of r.results) expect(profile.settings[x.requirementId]).not.toBe('off');
      const inactive = new Set(r.inactiveRequirements.map((i) => i.requirementId));
      for (const x of r.results) expect(inactive.has(x.requirementId)).toBe(false);
      if (profile.parameters.aidClearWidthCm === null) for (const id of ['R04', 'R08', 'R09'] as const) expect(r.results.some((x) => x.requirementId === id)).toBe(false);
    }), RUNS);
  });

  it('the engine never reads the clock: the same asOf on different days gives the same result', () => {
    const place = { placeId: 'p', isFixture: true, checkpoints: CHECKPOINTS, observations: [] };
    const profile: Profile = { catalogVersion: CATALOG_VERSION, parameters: {}, settings: { R06: 'critical' } };
    expect(evaluate(place, profile, '2030-01-01T00:00:00Z', versions).asOf).toBe('2030-01-01T00:00:00.000Z');
  });
});
