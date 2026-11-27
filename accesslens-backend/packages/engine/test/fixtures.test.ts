import { describe, expect, it } from 'vitest';
import { CATALOG_VERSION, ENGINE_VERSION, evaluate } from '../src/index.js';
import { ALL_DATASETS, CASES, buildProfile, fixturePlace, VARIANT_IDS } from './fixtures.js';

const versions = { engineVersion: ENGINE_VERSION, catalogVersion: CATALOG_VERSION };

describe('fixture files', () => {
  it('are all flagged dataset "fixture" (08 §12)', () => {
    expect(ALL_DATASETS).toEqual(['fixture', 'fixture', 'fixture']);
    expect(fixturePlace('FX-01').isFixture).toBe(true);
    for (const id of VARIANT_IDS) expect(fixturePlace(id).isFixture).toBe(true);
  });
});

describe('08 §12.2–12.3 expected results', () => {
  for (const c of CASES.cases) {
    it(`case ${c.id} (${c.fixture}, ${c.profile.template}) → ${c.expected.status}`, () => {
      const result = evaluate(fixturePlace(c.fixture), buildProfile(c.profile), CASES.asOf, versions);
      expect(result.status).toBe(c.expected.status);
      if (c.expected.chosenEntrance) expect(result.chosenEntrance?.checkpointId).toBe(c.expected.chosenEntrance);
      const byId = new Map(result.results.map((r) => [r.requirementId, r]));
      for (const [id, [state, reason, importance]] of Object.entries(c.expected.results)) {
        const r = byId.get(id as never);
        expect(r, `${id} present`).toBeDefined();
        expect(r!.state, `${id} state`).toBe(state);
        if (reason) expect(r!.reason, `${id} reason`).toBe(reason);
        if (importance) expect(r!.importance, `${id} importance`).toBe(importance);
        expect(r!.message.key).toBe(`${id}.${r!.reason}`);
      }
      for (const id of c.expected.absent ?? []) expect(byId.has(id as never), `${id} absent`).toBe(false);
      if (c.expected.inactive) expect(result.inactiveRequirements.map((r) => r.requirementId)).toEqual(c.expected.inactive);
      if (c.expected.coverage) expect(result.coverage).toEqual(c.expected.coverage);
      for (const [cp, failing] of Object.entries(c.expected.otherEntrances ?? {})) {
        expect(result.otherEntrances.find((o) => o.checkpointId === cp)?.failing).toEqual(failing);
      }
      for (const [id, notes] of Object.entries(c.expected.notes ?? {})) {
        expect(byId.get(id as never)?.notes).toEqual(expect.arrayContaining(notes));
      }
      expect(result.engineVersion).toBe(ENGINE_VERSION);
      expect(result.catalogVersion).toBe(CATALOG_VERSION);
      expect(result.asOf).toBe('2026-11-27T12:00:00.000Z');
      expect(result.isFixture).toBe(true);
    });
  }

  it('case A names the side entrance and lists the main entrance failing R01', () => {
    const r = evaluate(fixturePlace('FX-01'), buildProfile(CASES.cases[0]!.profile), CASES.asOf, versions);
    expect(r.chosenEntrance).toEqual({ checkpointId: 'E2', name: 'E2 Side entrance (east)' });
    expect(r.otherEntrances).toEqual([{ checkpointId: 'E1', name: 'E1 Main entrance (north)', failing: ['R01', 'R13'] }]);
    const r08 = r.results.find((x) => x.requirementId === 'R08')!;
    expect(r08.message).toEqual({ key: 'R08.WIDTH_BELOW_MINIMUM', args: { limit: 80, value: 78, uncertainty: 1, checkpoint: 'RR1 Ground-floor restroom' } });
    expect(r08.evidence).toEqual([{ observationId: 'fx01-rr1-door', measurementId: 'fx01-rr1-door-w', observedAt: '2026-11-20T09:00:00Z', tier: 2 }]);
    // Lead reason: results are sorted critical-first, worst state first.
    expect(r.results[0]!.requirementId).toBe('R03');
  });

  it(`${CASES.sameAsBase.fixture}: unconfirmed AI suggestions change nothing`, () => {
    for (const id of CASES.sameAsBase.cases) {
      const c = CASES.cases.find((x) => x.id === id)!;
      const profile = buildProfile(c.profile);
      expect(evaluate(fixturePlace(CASES.sameAsBase.fixture), profile, CASES.asOf, versions)).toEqual(
        evaluate(fixturePlace(CASES.sameAsBase.base), profile, CASES.asOf, versions),
      );
    }
  });

  it('M-E lists both entrances: E1 borderline door width is unknown, not failing', () => {
    const c = CASES.cases.find((x) => x.id === 'M-E')!;
    const r = evaluate(fixturePlace('FX-01-M'), buildProfile(c.profile), CASES.asOf, versions);
    expect(r.otherEntrances.map((o) => o.checkpointId)).toEqual(['E1']);
  });
});

describe('general facts (not personalised)', () => {
  it('FX-01 lists facts by checkpoint with tier, date and units', async () => {
    const { describeFacts, evidenceSummary } = await import('../src/index.js');
    const facts = describeFacts(fixturePlace('FX-01'), CASES.asOf);
    const at = (cp: string | null, key: string) => facts.filter((f) => f.checkpointId === cp && f.key === key);
    expect(at('E1', 'steps.count')).toEqual([expect.objectContaining({ value: 4, unit: 'count', tier: 2, state: 'known', featureType: 'stairs' })]);
    expect(at('E2', 'ramp.present')[0]).toMatchObject({ value: true, tier: 3 });
    expect(at('RR1', 'door.clear_width_cm')).toEqual([expect.objectContaining({ value: 78, uncertainty: 1, unit: 'cm', measurementIds: ['fx01-rr1-door-w'] })]);
    expect(at(null, 'place.level_count')[0]).toMatchObject({ value: 3 });
    expect(facts.some((f) => f.key === 'ramp.slope_percent')).toBe(false); // not measured: no invented value
    expect(evidenceSummary(facts)).toEqual({ observations: 13, venueDeclared: 0, checkpoints: 6, lastObservedAt: '2026-11-22T10:00:00Z' });
  });

  it('stale and ineligible evidence is labelled stale or left out', async () => {
    const { describeFacts } = await import('../src/index.js');
    const s = describeFacts(fixturePlace('FX-01-S'), CASES.asOf);
    expect(s.find((f) => f.key === 'elevator.status')).toMatchObject({ state: 'stale', value: null });
    expect(describeFacts(fixturePlace('FX-01-AI'), CASES.asOf)).toEqual(describeFacts(fixturePlace('FX-01'), CASES.asOf));
    expect(describeFacts(fixturePlace('FX-00'), CASES.asOf)).toEqual([]);
  });
});
