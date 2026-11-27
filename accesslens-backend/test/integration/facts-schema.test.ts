/**
 * Phase 03 schema (migration 0007_p03_facts): measurements, verifications, reviews exist, enum CHECK
 * lists equal the contract registries, and the trust constraints hold. Drops and recreates the public
 * schema of the TEST database (same guard as db.test.ts).
 */
import { MEASUREMENT_METHODS, MEASUREMENT_QUANTITIES, MEASUREMENT_UNITS, REVIEW_MODERATION_STATES, VERIFICATION_VERDICTS } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { uuidv7 } from '../../src/common/ids.js';
import { createPool, runMigrations } from '../../src/db/database.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('facts schema (integration)', () => {
  let pool: pg.Pool;
  let userId: string;
  let otherId: string;
  let placeId: string;
  let observationId: string;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at an accesslens_test database');
    pool = createPool(url!);
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    userId = uuidv7();
    otherId = uuidv7();
    placeId = uuidv7();
    observationId = uuidv7();
    await pool.query(`INSERT INTO users (id, kind, role) VALUES ($1, 'guest', 'contributor'), ($2, 'guest', 'contributor')`, [userId, otherId]);
    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source)
       VALUES ($1, 'Facts test place', 'education', ST_SetSRID(ST_MakePoint(20.25, 10.5), 4326)::geography, 'map_pin')`,
      [placeId],
    );
    await pool.query(
      `INSERT INTO observations (id, place_id, feature_type, attributes, attributes_schema_version, origin, review_state, visibility,
                                 temporal_class, observed_at, created_by, confirmed_by, published_at)
       VALUES ($1, $2, 'door', '{}', '1.0', 'manual', 'confirmed', 'published', 'structural', now(), $3, $3, now())`,
      [observationId, placeId, userId],
    );
  });

  afterAll(async () => {
    await pool?.end();
  });

  it('creates the three Phase 03 tables', async () => {
    const { rows } = await pool.query<{ table_name: string }>(`SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'`);
    expect(rows.map((r) => r.table_name)).toEqual(expect.arrayContaining(['measurements', 'verifications', 'reviews']));
  });

  it.each([
    ['measurements', 'measurements_quantity_check', MEASUREMENT_QUANTITIES],
    ['measurements', 'measurements_unit_check', MEASUREMENT_UNITS],
    ['measurements', 'measurements_method_check', MEASUREMENT_METHODS],
    ['verifications', 'verifications_verdict_check', VERIFICATION_VERDICTS],
    ['reviews', 'reviews_moderation_state_check', REVIEW_MODERATION_STATES],
  ] as const)('%s.%s equals the contract registry', async (table, name, values) => {
    const { rows } = await pool.query<{ def: string }>(
      `SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint WHERE conrelid = $1::regclass AND conname = $2`,
      [table, name],
    );
    expect(rows).toHaveLength(1);
    expect([...rows[0]!.def.matchAll(/'([^']+)'::text/g)].map((m) => m[1])).toEqual([...values]);
  });

  const measurement = (over: Record<string, unknown> = {}) => {
    const row = { id: uuidv7(), observation_id: observationId, quantity: 'clear_width', value: 85, unit: 'cm', method: 'tape_measure', uncertainty: 1, ...over };
    return pool.query(
      `INSERT INTO measurements (id, observation_id, quantity, value, unit, method, uncertainty, measured_at) VALUES ($1, $2, $3, $4, $5, $6, $7, now())`,
      [row.id, row.observation_id, row.quantity, row.value, row.unit, row.method, row.uncertainty],
    );
  };

  it('accepts a valid measurement and rejects unit/quantity mismatches and negative values', async () => {
    await expect(measurement()).resolves.toBeDefined();
    await expect(measurement({ quantity: 'slope', unit: 'percent', value: 6.5, method: 'digital_level', uncertainty: 0.5 })).resolves.toBeDefined();
    await expect(measurement({ quantity: 'clear_width', unit: 'percent' })).rejects.toThrow(/measurements_unit_matches_quantity/);
    await expect(measurement({ quantity: 'step_count', unit: 'cm' })).rejects.toThrow(/measurements_unit_matches_quantity/);
    await expect(measurement({ value: -1 })).rejects.toThrow(/measurements_value_non_negative/);
    await expect(measurement({ uncertainty: -0.5 })).rejects.toThrow(/measurements_uncertainty_check/);
    await expect(measurement({ method: 'guess' })).rejects.toThrow(/measurements_method_check/);
  });

  it('verifications are unique per observation, verifier and verdict', async () => {
    const insert = (verdict: string) =>
      pool.query(`INSERT INTO verifications (id, observation_id, verifier_id, verdict) VALUES ($1, $2, $3, $4)`, [uuidv7(), observationId, otherId, verdict]);
    await insert('confirm');
    await expect(insert('confirm')).rejects.toThrow(/verifications_observation_id_verifier_id_verdict_unique/);
    await expect(insert('dispute')).resolves.toBeDefined();
    await expect(insert('maybe')).rejects.toThrow(/verifications_verdict_check/);
  });

  it('reviews: one per author and place, answers must be an object, body ≤ 2000 chars', async () => {
    const insert = (author: string, answers: string, body: string | null = null) =>
      pool.query(`INSERT INTO reviews (id, place_id, author_id, answers, body) VALUES ($1, $2, $3, $4::jsonb, $5)`, [uuidv7(), placeId, author, answers, body]);
    await insert(userId, '{"stepFreeEntry":"yes"}');
    await expect(insert(userId, '{}')).rejects.toThrow(/reviews_place_id_author_id_unique/);
    await expect(insert(otherId, '[]')).rejects.toThrow(/reviews_answers_is_object/);
    await expect(insert(otherId, '{}', 'x'.repeat(2001))).rejects.toThrow(/reviews_body_length/);
  });

  it('deleting an observation cascades to its measurements and verifications', async () => {
    const obs = uuidv7();
    await pool.query(
      `INSERT INTO observations (id, feature_type, attributes, attributes_schema_version, origin, review_state, temporal_class, observed_at, created_by)
       VALUES ($1, 'ramp', '{}', '1.0', 'manual', 'confirmed', 'structural', now(), $2)`,
      [obs, userId],
    );
    await measurement({ observation_id: obs, quantity: 'slope', unit: 'percent', method: 'digital_level' });
    await pool.query(`INSERT INTO verifications (id, observation_id, verifier_id, verdict) VALUES ($1, $2, $3, 'confirm')`, [uuidv7(), obs, otherId]);
    await pool.query(`DELETE FROM observations WHERE id = $1`, [obs]);
    const { rows } = await pool.query(`SELECT (SELECT count(*) FROM measurements WHERE observation_id = $1) + (SELECT count(*) FROM verifications WHERE observation_id = $1) AS n`, [obs]);
    expect(Number(rows[0].n)).toBe(0);
  });
});
