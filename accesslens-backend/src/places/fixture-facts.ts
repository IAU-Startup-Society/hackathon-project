/**
 * Labelled demo fixture facts for the seeded FX-01 "Fixture Hall" (08 §12.1), used only while that
 * fixture place has no published observations in the database. Never used for real places and never
 * served in production (fixture places are hidden there). IDs are mapped deterministically onto the
 * seeded checkpoint ids, so the app can link results to checkpoints.
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import type { EngineCheckpoint, PlaceFacts } from '@accesslens/engine';
import { stableUuid } from '../common/ids.js';
import { FX01 } from '../seed/fixtures.js';

interface FixtureFile {
  dataset: 'fixture';
  place: PlaceFacts;
}

export const FX01_PLACE_ID = stableUuid(`place:${FX01.key}`);

let cached: Omit<PlaceFacts, 'checkpoints'> | null = null;

function load(): Omit<PlaceFacts, 'checkpoints'> {
  if (cached) return cached;
  const path = createRequire(import.meta.url).resolve('@accesslens/engine/fixtures/fx-01.json');
  const file = JSON.parse(readFileSync(path, 'utf8')) as FixtureFile;
  if (file.dataset !== 'fixture') throw new Error('FX-01 file is not flagged as a fixture');
  const cp = (key: string | null) => (key === null ? null : stableUuid(`checkpoint:${FX01.key}:${key}`));
  const obsId = (id: string) => stableUuid(`fixture-observation:${FX01.key}:${id}`);
  cached = {
    placeId: FX01_PLACE_ID,
    isFixture: true,
    observations: file.place.observations.map((o) => ({
      ...o,
      id: obsId(o.id),
      checkpointId: cp(o.checkpointId),
      measurements: o.measurements.map((m) => ({ ...m, id: obsId(m.id) })),
      verifications: o.verifications.map((v) => ({ ...v, id: obsId(v.id) })),
    })),
  };
  return cached;
}

/** FX-01 facts on the seeded checkpoints (only checkpoints that exist in the database are kept). */
export function fx01FixtureFacts(checkpoints: readonly EngineCheckpoint[]): PlaceFacts {
  const base = load();
  const ids = new Set(checkpoints.map((c) => c.id));
  return {
    ...base,
    checkpoints,
    observations: base.observations.filter((o) => o.checkpointId === null || ids.has(o.checkpointId)),
  };
}
