/**
 * POST /v1/places (P02-T19, ADR-021) against the real test database.
 * Drops and recreates the TEST database schema.
 */
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { DuplicateCandidate, GuestSession, PlaceDetail, PlaceList, ProblemDetails } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('POST /v1/places (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let token: string;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must be a test database');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-pw-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    app = await createApp(
      loadConfig({
        DATABASE_URL: url!,
        JWT_ACCESS_SECRET: 'integration-'.repeat(4),
        STORAGE_LOCAL_DIR: join(dir, 'storage'),
        RATE_LIMIT_PER_MINUTE: '10000',
        LOG_LEVEL: 'silent',
        APP_ENV: 'test',
      }),
    );
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
    inject = injector(app);
    const g = expectContract(GuestSession, (await inject({ method: 'POST', url: '/v1/auth/guest', payload: {} })).json());
    token = g.accessToken;
    await pool.query(`UPDATE users SET role = 'contributor' WHERE id = $1`, [g.user.id]);
  });

  afterAll(async () => {
    await app?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const bearer = (t: string) => ({ authorization: `Bearer ${t}` });
  /** 409 possible_duplicate: a ProblemDetails body plus `candidates[]` (DuplicateCandidate). */
  const duplicate = (res: Awaited<ReturnType<typeof inject>>) => {
    expect(res.statusCode).toBe(409);
    const { candidates, ...problem } = res.json() as { candidates: unknown[] };
    expect(ProblemDetails.parse(problem).code).toBe('possible_duplicate');
    return candidates.map((c) => DuplicateCandidate.parse(c));
  };
  const post = (payload: object, t = token) => inject({ method: 'POST', url: '/v1/places', headers: bearer(t), payload });
  // Synthetic coordinates in open water, far from any real venue.
  const base = { name: 'Test Hall A', category: 'education', location: { lat: 12.0, lon: 22.0, accuracyM: 35, source: 'gps_capture' } };

  it('creates a place from a GPS fix with its accuracy; the creator is recorded', async () => {
    const res = await post({ ...base, externalRef: { provider: 'apple_maps', id: 'I-TEST-123' } });
    expect(res.statusCode).toBe(201);
    const place = expectContract(PlaceDetail, res.json());
    expect(place).toMatchObject({ name: 'Test Hall A', category: 'education', isFixture: false });
    expect(place.location).toMatchObject({ lat: 12, lon: 22, accuracyM: 35, source: 'gps_capture' });
    const row = (await pool.query(`SELECT created_by IS NOT NULL AS has_creator FROM places WHERE id = $1`, [place.id])).rows[0];
    expect(row.has_creator).toBe(true);
    const ref = (await pool.query(`SELECT provider, external_id, attribution, license FROM place_external_refs WHERE place_id = $1`, [place.id])).rows;
    expect(ref).toEqual([{ provider: 'apple_maps', external_id: 'I-TEST-123', attribution: null, license: null }]);
    // It is visible to the nearby (viewport) query the app runs around the fix.
    const list = expectContract(
      PlaceList,
      (await inject({ method: 'GET', url: '/v1/places?bbox=21.998,11.998,22.002,12.002', headers: bearer(token) })).json(),
    );
    expect(list.items.map((p) => p.id)).toContain(place.id);
  });

  it('returns 409 possible_duplicate with candidates within 75 m, unless confirmed', async () => {
    const near = { ...base, name: 'Another name', location: { lat: 12.0004, lon: 22.0, source: 'map_pin' } }; // ≈ 44 m
    const dup = duplicate(await post(near));
    expect(dup).toHaveLength(1);
    const c = dup[0]!;
    expect(c.name).toBe('Test Hall A');
    expect(c.distanceM).toBeGreaterThan(40);
    expect(c.distanceM).toBeLessThan(50);
    const forced = await post({ ...near, confirmNotDuplicate: true });
    expect(forced.statusCode).toBe(201);
    expect(expectContract(PlaceDetail, forced.json()).location.source).toBe('map_pin');
    // ≈ 220 m away: no candidates.
    expect((await post({ ...base, name: 'Far', location: { lat: 12.002, lon: 22.0, source: 'gps_capture' } })).statusCode).toBe(201);
  });

  it('an Apple Place ID already linked is a duplicate even with confirmNotDuplicate', async () => {
    const res = await post({ ...base, location: { lat: 13, lon: 23, source: 'gps_capture' }, externalRef: { provider: 'apple_maps', id: 'I-TEST-123' }, confirmNotDuplicate: true });
    expect(duplicate(res).map((c) => c.name)).toEqual(['Test Hall A']);
  });

  it('guests cannot create places; bad input is 400', async () => {
    const g = expectContract(GuestSession, (await inject({ method: 'POST', url: '/v1/auth/guest', payload: {} })).json());
    expectProblem(await post({ ...base, location: { lat: 14, lon: 24, source: 'gps_capture' } }, g.accessToken), 403, 'forbidden');
    expectProblem(await post({ ...base, name: '' }), 400, 'validation_failed');
    expectProblem(await post({ ...base, location: { lat: 91, lon: 0, source: 'gps_capture' } }), 400, 'validation_failed');
    expectProblem(await post({ ...base, location: { lat: 1, lon: 1, source: 'osm_import' } }), 400, 'validation_failed');
  });
});
