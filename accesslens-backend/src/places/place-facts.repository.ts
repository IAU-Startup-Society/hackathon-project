/**
 * Assembles engine `PlaceFacts` (08 §6) from published observations, their measurements and
 * verifications (06 §4.6). The engine applies the full eligibility rules; the SQL only narrows to
 * published, human-reviewed rows. FX-01 falls back to labelled fixture facts while it has none.
 */
import { Inject, Injectable } from '@nestjs/common';
import type { EngineCheckpoint, EngineObservation, EvidenceTier, PlaceFacts } from '@accesslens/engine';
import pg from 'pg';
import { PG_POOL } from '../db/database.js';
import { FX01_PLACE_ID, fx01FixtureFacts } from './fixture-facts.js';

export interface LoadedFacts {
  facts: PlaceFacts;
  /** True when the facts are the labelled FX-01 demo fixture, not database observations. */
  fromFixture: boolean;
}

interface ObservationRow {
  id: string;
  place_id: string;
  checkpoint_id: string | null;
  feature_type: string;
  attributes: Record<string, unknown>;
  origin: string;
  review_state: string;
  visibility: string;
  temporal_class: string;
  verification_level: string;
  observed_at: Date;
  valid_until: Date | null;
  superseded_by: string | null;
}

/** Tier of a verifier from their role (08 §6.2): verifier/admin = professional (4), others = contributor (2). */
const verifierTier = (role: string): EvidenceTier => (role === 'verifier' || role === 'admin' ? 4 : 2);

@Injectable()
export class PlaceFactsRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /**
   * Facts for each requested place (the caller has already checked visibility).
   * `places` maps place id → is_fixture.
   */
  async load(places: ReadonlyMap<string, boolean>, includeFixtures: boolean): Promise<Map<string, LoadedFacts>> {
    const ids = [...places.keys()];
    const out = new Map<string, LoadedFacts>();
    if (ids.length === 0) return out;

    const [cps, obs] = await Promise.all([
      this.pool.query<{ id: string; place_id: string; type: string; name: string; is_primary_entrance: boolean; on_main_route: boolean }>(
        `SELECT id, place_id, type, name, is_primary_entrance, on_main_route
         FROM checkpoints WHERE place_id = ANY($1::uuid[]) AND status = 'active' AND ($2::boolean OR NOT is_fixture)`,
        [ids, includeFixtures],
      ),
      this.pool.query<ObservationRow>(
        `SELECT id, place_id, checkpoint_id, feature_type, attributes, origin, review_state, visibility, temporal_class,
                verification_level, observed_at, valid_until, superseded_by
         FROM observations
         WHERE place_id = ANY($1::uuid[]) AND visibility = 'published' AND review_state IN ('confirmed', 'corrected')
           AND ($2::boolean OR NOT is_fixture)
           -- Evidence on a connection belongs to routing (docs/indoor-platform/06), not to place-level facts.
           AND connection_id IS NULL`,
        [ids, includeFixtures],
      ),
    ]);
    const obsIds = obs.rows.map((o) => o.id);
    const [ms, vs] = obsIds.length === 0
      ? [{ rows: [] }, { rows: [] }]
      : await Promise.all([
          this.pool.query<{ id: string; observation_id: string; quantity: string; value: string; unit: string; method: string; uncertainty: string | null; measured_at: Date }>(
            `SELECT id, observation_id, quantity, value::text AS value, unit, method, uncertainty::text AS uncertainty, measured_at
             FROM measurements WHERE observation_id = ANY($1::uuid[])`,
            [obsIds],
          ),
          this.pool.query<{ id: string; observation_id: string; verdict: string; created_at: Date; role: string }>(
            `SELECT v.id, v.observation_id, v.verdict, v.created_at, u.role
             FROM verifications v JOIN users u ON u.id = v.verifier_id WHERE v.observation_id = ANY($1::uuid[])`,
            [obsIds],
          ),
        ]);

    const checkpointsBy = groupBy(cps.rows, (r) => r.place_id);
    const measurementsBy = groupBy(ms.rows, (r) => r.observation_id);
    const verificationsBy = groupBy(vs.rows, (r) => r.observation_id);
    const observationsBy = groupBy(obs.rows, (r) => r.place_id);

    for (const [placeId, isFixture] of places) {
      const checkpoints: EngineCheckpoint[] = (checkpointsBy.get(placeId) ?? []).map((c) => ({
        id: c.id,
        type: c.type,
        name: c.name,
        isPrimaryEntrance: c.is_primary_entrance,
        onMainRoute: c.on_main_route,
      }));
      const rows = observationsBy.get(placeId) ?? [];
      if (rows.length === 0 && isFixture && includeFixtures && placeId === FX01_PLACE_ID) {
        out.set(placeId, { facts: fx01FixtureFacts(checkpoints), fromFixture: true });
        continue;
      }
      const observations: EngineObservation[] = rows.map((o) => ({
        id: o.id,
        checkpointId: o.checkpoint_id,
        featureType: o.feature_type,
        attributes: o.attributes,
        origin: o.origin,
        reviewState: o.review_state,
        publicationState: o.visibility,
        temporalClass: o.temporal_class,
        verificationLevel: o.verification_level,
        observedAt: o.observed_at.toISOString(),
        validUntil: o.valid_until?.toISOString() ?? null,
        supersededBy: o.superseded_by,
        measurements: (measurementsBy.get(o.id) ?? []).map((m) => ({
          id: m.id,
          quantity: m.quantity,
          value: Number(m.value),
          unit: m.unit,
          method: m.method,
          uncertainty: m.uncertainty === null ? null : Number(m.uncertainty),
          measuredAt: m.measured_at.toISOString(),
        })),
        verifications: (verificationsBy.get(o.id) ?? []).map((v) => ({
          id: v.id,
          verdict: v.verdict as EngineObservation['verifications'][number]['verdict'],
          tier: verifierTier(v.role),
          createdAt: v.created_at.toISOString(),
        })),
      }));
      out.set(placeId, { facts: { placeId, isFixture, checkpoints, observations }, fromFixture: false });
    }
    return out;
  }
}

function groupBy<T>(rows: readonly T[], key: (r: T) => string): Map<string, T[]> {
  const m = new Map<string, T[]>();
  for (const r of rows) {
    const k = key(r);
    const list = m.get(k);
    if (list) list.push(r);
    else m.set(k, [r]);
  }
  return m;
}
