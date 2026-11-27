/** Test helpers: load the JSON fixtures (08 §12) and build profiles from template + edits. */
import casesJson from '../fixtures/cases.json' with { type: 'json' };
import fx01Json from '../fixtures/fx-01.json' with { type: 'json' };
import variantsJson from '../fixtures/variants.json' with { type: 'json' };
import { type EngineObservation, type PlaceFacts, type Profile, profileFromTemplate } from '../src/index.js';

const clone = <T>(v: T): T => JSON.parse(JSON.stringify(v)) as T;

interface FixtureFile { dataset: 'fixture'; id: string; asOf: string; place: PlaceFacts }
interface Variant { id: string; label: string; replace?: EngineObservation[]; add?: EngineObservation[]; remove?: string[]; removeAll?: boolean }
export interface ProfileSpec { template: string; settings?: Profile['settings']; parameters?: Profile['parameters'] }
export interface Case {
  id: string;
  fixture: string;
  profile: ProfileSpec;
  expected: {
    status: string;
    chosenEntrance?: string;
    results: Record<string, [string, string?, string?]>;
    absent?: string[];
    inactive?: string[];
    coverage?: { known: number; applicable: number; weighted: number };
    otherEntrances?: Record<string, string[]>;
    entranceResults?: Record<string, Record<string, string>>;
    notes?: Record<string, string[]>;
  };
}

export const FX01 = fx01Json as unknown as FixtureFile;
const VARIANTS = variantsJson as unknown as { dataset: 'fixture'; variants: Variant[] };
export const CASES = casesJson as unknown as { dataset: 'fixture'; asOf: string; cases: Case[]; sameAsBase: { fixture: string; base: string; cases: string[] } };
export const VARIANT_IDS = VARIANTS.variants.map((v) => v.id);
export const ALL_DATASETS = [FX01, VARIANTS, CASES].map((f) => f.dataset);

export function fixturePlace(id: string): PlaceFacts {
  const base = clone(FX01.place);
  if (id === 'FX-01') return base;
  const v = VARIANTS.variants.find((x) => x.id === id);
  if (!v) throw new Error(`unknown fixture ${id}`);
  let obs = v.removeAll ? [] : base.observations.filter((o) => !(v.remove ?? []).includes(o.id));
  for (const r of v.replace ?? []) {
    if (!obs.some((o) => o.id === r.id)) throw new Error(`${id}: replace target ${r.id} missing`);
    obs = obs.map((o) => (o.id === r.id ? clone(r) : o));
  }
  obs = [...obs, ...clone(v.add ?? [])];
  return { ...base, observations: obs };
}

export function buildProfile(spec: ProfileSpec): Profile {
  const p = profileFromTemplate(spec.template);
  if (!p) throw new Error(`unknown template ${spec.template}`);
  return { ...p, settings: { ...p.settings, ...spec.settings }, parameters: { ...p.parameters, ...spec.parameters } };
}
