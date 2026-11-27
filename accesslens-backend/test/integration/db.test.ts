/**
 * Integration tests against the real PostgreSQL 18 + PostGIS test database
 * (accesslens_test on port 5433, created by docker/db/init). Skipped when
 * TEST_DATABASE_URL is not set. They DROP and recreate the public schema, so the
 * URL must point at a disposable test database.
 */
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { hashInviteCode } from '../../src/auth/invite-code.js';
import { stableUuid, uuidv7 } from '../../src/common/ids.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { FX01 } from '../../src/seed/fixtures.js';
import { seedDatabase } from '../../src/seed/seed.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('database (integration)', () => {
  let pool: pg.Pool;
  let dir: string;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) {
      throw new Error('TEST_DATABASE_URL must point at the accesslens_test database');
    }
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-it-'));
    // Start from an empty database: drop everything the migrations create, extensions included.
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
  });

  afterAll(async () => {
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  it('applies all migrations from empty, then again as a no-op', async () => {
    await runMigrations(pool);
    await runMigrations(pool);
    const { rows } = await pool.query<{ table_name: string }>(
      `SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' ORDER BY 1`,
    );
    expect(rows.map((r) => r.table_name)).toEqual(
      expect.arrayContaining([
        'auth_sessions',
        'checkpoints',
        'invite_codes',
        'place_external_refs',
        'place_floors',
        'places',
        'users',
      ]),
    );
    const ext = await pool.query<{ extname: string }>(`SELECT extname FROM pg_extension ORDER BY 1`);
    expect(ext.rows.map((r) => r.extname)).toEqual(expect.arrayContaining(['citext', 'pg_trgm', 'postgis']));
    const col = await pool.query<{ t: string }>(
      `SELECT format_type(atttypid, atttypmod) AS t FROM pg_attribute
       WHERE attrelid = 'places'::regclass AND attname = 'location'`,
    );
    expect(col.rows[0]?.t).toBe('geography(Point,4326)');
  });

  it('enforces CHECK constraints from 06 §4', async () => {
    const id = uuidv7();
    await expect(
      pool.query(`INSERT INTO users (id, kind, role) VALUES ($1, 'guest', 'superuser')`, [id]),
    ).rejects.toThrow(/users_role_check/);
    await expect(
      pool.query(
        `INSERT INTO places (id, name, category, location, location_source)
         VALUES ($1, 'x', 'casino', ST_SetSRID(ST_MakePoint(29, 41), 4326)::geography, 'map_pin')`,
        [id],
      ),
    ).rejects.toThrow(/places_category_check/);
    await expect(
      pool.query(
        `INSERT INTO places (id, name, category, location, location_source, status)
         VALUES ($1, 'x', 'other', ST_SetSRID(ST_MakePoint(29, 41), 4326)::geography, 'map_pin', 'merged')`,
        [id],
      ),
    ).rejects.toThrow(/places_merged_needs_target/);
    await expect(
      pool.query(
        `INSERT INTO invite_codes (id, code_hash, role_granted, max_uses, uses, expires_at)
         VALUES ($1, $2, 'contributor', 1, 2, now())`,
        [id, hashInviteCode('AL-TEST')],
      ),
    ).rejects.toThrow(/invite_codes_uses_check/);
  });

  it('seeds FX-01 as a labelled fixture and reports the pilot as pending', async () => {
    const res = await seedDatabase(pool, { appEnv: 'test', pilotFile: join(dir, 'missing.json') });
    expect(res.pilotPending).toBe(true);
    expect(res.fixturePlaceIds).toEqual([stableUuid(`place:${FX01.key}`)]);
    const { rows } = await pool.query(
      `SELECT name, is_fixture, ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lon FROM places`,
    );
    expect(rows).toEqual([{ name: 'Demo fixture · Fixture Hall (FX-01)', is_fixture: true, lat: 40.85, lon: 28.85 }]);
    const cps = await pool.query(`SELECT count(*)::int AS n, bool_and(is_fixture) AS all_fixture FROM checkpoints`);
    expect(cps.rows[0]).toEqual({ n: FX01.checkpoints.length, all_fixture: true });
  });

  it('is idempotent and loads a pilot file when present (non-fixture)', async () => {
    const pilotFile = join(dir, 'pilot.json');
    await writeFile(
      pilotFile,
      JSON.stringify({
        places: [
          {
            key: 'it-place',
            name: 'Integration Test Building',
            category: 'education',
            location: { lat: 10.5, lon: 20.25 },
            floors: [{ levelIndex: 0, label: 'Ground' }],
            checkpoints: [
              { key: 'E1', type: 'entrance', name: 'Front door', isPrimaryEntrance: true, levelIndex: 0, location: { lat: 10.5001, lon: 20.25 } },
              { key: 'E2', type: 'entrance', name: 'Back door', levelIndex: 0 },
            ],
          },
        ],
      }),
    );
    const first = await seedDatabase(pool, { appEnv: 'test', pilotFile });
    const second = await seedDatabase(pool, { appEnv: 'test', pilotFile });
    expect(second).toEqual(first);
    const places = await pool.query(`SELECT count(*)::int AS n FROM places`);
    expect(places.rows[0].n).toBe(2);
    const pilot = await pool.query(
      `SELECT is_fixture, ST_X(location::geometry) AS lon, ST_Y(location::geometry) AS lat FROM places WHERE id = $1`,
      [first.pilotPlaceIds[0]],
    );
    // Longitude first in ST_MakePoint: lon 20.25, lat 10.5.
    expect(pilot.rows[0]).toEqual({ is_fixture: false, lon: 20.25, lat: 10.5 });

    // Moving the primary entrance from E1 to E2 must not violate one_primary_entrance.
    await writeFile(
      pilotFile,
      JSON.stringify({
        places: [
          {
            key: 'it-place',
            name: 'Integration Test Building',
            category: 'education',
            location: { lat: 10.5, lon: 20.25 },
            floors: [{ levelIndex: 0, label: 'Ground' }],
            checkpoints: [{ key: 'E2', type: 'entrance', name: 'Back door', isPrimaryEntrance: true, levelIndex: 0 }],
          },
        ],
      }),
    );
    await seedDatabase(pool, { appEnv: 'test', pilotFile });
    const cps = await pool.query(
      `SELECT name, is_primary_entrance, status FROM checkpoints WHERE place_id = $1 ORDER BY name`,
      [first.pilotPlaceIds[0]],
    );
    expect(cps.rows).toEqual([
      { name: 'Back door', is_primary_entrance: true, status: 'active' },
      { name: 'Front door', is_primary_entrance: false, status: 'archived' },
    ]);
  });

  it('skips fixtures in production', async () => {
    const res = await seedDatabase(pool, { appEnv: 'production', pilotFile: join(dir, 'missing.json') });
    expect(res.fixturePlaceIds).toEqual([]);
  });

  it('rejects the committed example file (placeholders)', async () => {
    const example = new URL('../../seed/pilot/pilot-place.example.json', import.meta.url).pathname;
    await expect(seedDatabase(pool, { appEnv: 'test', pilotFile: example })).rejects.toThrow(/placeholder/);
  });
});
