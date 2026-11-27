/**
 * General (non-personal) facts of a place for the "What's here" section (04 §5.4, 08 §10):
 * what eligible evidence says, with tier, date and sources — independent of any profile.
 */
import { PLACE_BUCKET, ResolvedPlace, cmp, parseTime } from './resolve.js';
import type { EvidenceTier, FactValue, NoteCode, PlaceFacts } from './types.js';

export interface GeneralFact {
  /** `null` = place level. */
  checkpointId: string | null;
  key: string;
  featureType: string;
  state: 'known' | 'conflicting' | 'stale';
  value: FactValue | null;
  unit: 'cm' | 'percent' | 'count' | null;
  /** ± in `unit`, for measurements. */
  uncertainty: number | null;
  tier: EvidenceTier | null;
  lastObservedAt: string | null;
  observationIds: string[];
  measurementIds: string[];
  notes: NoteCode[];
}

const FEATURE_OF: Record<string, string> = {
  step_free_route: 'entrance',
  step_free_via: 'entrance',
  'steps.count': 'stairs',
  'handrail.sides': 'handrail',
  'ramp.present': 'ramp',
  'door.operation': 'door',
  'elevator.present': 'elevator',
  'elevator.status': 'elevator',
  'surface.condition': 'surface',
  'seating.present': 'seating',
  'restroom.accessible_designated': 'accessible_restroom',
  'place.level_count': 'place_survey',
  'place.accessible_restroom_absent': 'place_survey',
  'place.seating_absent': 'place_survey',
  'place.elevator_absent': 'place_survey',
  'door.clear_width_cm': 'door',
  'passage.clear_width_cm': 'passage',
  'ramp.slope_percent': 'ramp',
  'restroom.turning_diameter_cm': 'accessible_restroom',
  'obstruction.active': 'obstruction',
  'route.clear_confirmed_at': 'route_check',
};

const UNIT_OF: Record<string, GeneralFact['unit']> = {
  'steps.count': 'count',
  'door.clear_width_cm': 'cm',
  'passage.clear_width_cm': 'cm',
  'restroom.turning_diameter_cm': 'cm',
  'ramp.slope_percent': 'percent',
};

const latest = (dates: string[]): string | null =>
  dates.length === 0 ? null : dates.reduce((a, b) => (parseTime(b) > parseTime(a) ? b : a));
const round1 = (n: number) => Math.round(n * 10) / 10;

export function describeFacts(place: PlaceFacts, asOf: string): GeneralFact[] {
  const rp = new ResolvedPlace(place, parseTime(asOf));
  const cp = (bucket: string) => (bucket === PLACE_BUCKET ? null : bucket);
  const out: GeneralFact[] = [];

  for (const [bucket, f] of rp.allFacts()) {
    if (f.state === 'none') continue;
    out.push({
      checkpointId: cp(bucket),
      key: f.key,
      featureType: FEATURE_OF[f.key] ?? 'other',
      state: f.state === 'value' ? 'known' : f.state,
      value: f.value,
      unit: UNIT_OF[f.key] ?? null,
      uncertainty: null,
      tier: f.tier,
      lastObservedAt: latest(f.evidence.map((e) => e.observedAt)),
      observationIds: [...new Set(f.evidence.map((e) => e.observationId))].sort(),
      measurementIds: [],
      notes: [...new Set(f.notes)].sort(),
    });
  }

  for (const [bucket, set] of rp.allMeasurementSets()) {
    if (set.candidates.length === 0) {
      if (set.excludedByFreshness > 0) {
        out.push({ checkpointId: cp(bucket), key: set.key, featureType: FEATURE_OF[set.key] ?? 'other', state: 'stale', value: null, unit: UNIT_OF[set.key] ?? null, uncertainty: null, tier: null, lastObservedAt: null, observationIds: [], measurementIds: [], notes: [] });
      }
      continue;
    }
    // Show the highest-tier measurements; disagreement between them is visible as several lines.
    const top = Math.max(...set.candidates.map((c) => c.tier));
    for (const c of set.candidates.filter((x) => x.tier === top)) {
      out.push({
        checkpointId: cp(bucket),
        key: set.key,
        featureType: FEATURE_OF[set.key] ?? 'other',
        state: 'known',
        value: round1(c.value),
        unit: UNIT_OF[set.key] ?? null,
        uncertainty: round1(c.uncertainty),
        tier: c.tier,
        lastObservedAt: c.observedAt,
        observationIds: [c.observationId],
        measurementIds: [c.measurementId],
        notes: c.venueDeclared ? ['VENUE_DECLARED_ONLY'] : [],
      });
    }
  }

  for (const o of rp.obstructions) {
    out.push({ checkpointId: cp(o.bucket), key: 'obstruction.active', featureType: 'obstruction', state: 'known', value: true, unit: null, uncertainty: null, tier: o.tier, lastObservedAt: o.observedAt, observationIds: [o.observationId], measurementIds: [], notes: [] });
  }
  for (const c of rp.routeChecks) {
    out.push({ checkpointId: cp(c.bucket), key: 'route.clear_confirmed_at', featureType: 'route_check', state: 'known', value: c.observedAt, unit: null, uncertainty: null, tier: c.tier, lastObservedAt: c.observedAt, observationIds: [c.observationId], measurementIds: [], notes: [] });
  }

  return out.sort((a, b) => cmp(a.checkpointId ?? '', b.checkpointId ?? '') || cmp(a.key, b.key) || cmp(a.measurementIds[0] ?? a.observationIds[0] ?? '', b.measurementIds[0] ?? b.observationIds[0] ?? ''));
}

/** Count of eligible observations behind the facts, and of venue-declared ones (provenance, 04 §5.4 item 8). */
export function evidenceSummary(facts: readonly GeneralFact[]): { observations: number; venueDeclared: number; checkpoints: number; lastObservedAt: string | null } {
  const obs = new Set<string>();
  const venue = new Set<string>();
  const cps = new Set<string>();
  const dates: string[] = [];
  for (const f of facts) {
    if (f.state === 'stale') continue;
    for (const id of f.observationIds) {
      obs.add(id);
      if (f.notes.includes('VENUE_DECLARED_ONLY')) venue.add(id);
    }
    if (f.checkpointId) cps.add(f.checkpointId);
    if (f.lastObservedAt) dates.push(f.lastObservedAt);
  }
  return { observations: obs.size, venueDeclared: venue.size, checkpoints: cps.size, lastObservedAt: latest(dates) };
}
