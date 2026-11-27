/**
 * Phase 04 checkpoints and connections API (07 §4.5) against the real test database. Responses are
 * validated with the contract schemas (expectContract: parses AND has no extra fields).
 */
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { Checkpoint, CheckpointConnection, CheckpointConnectionList, CheckpointList, GuestSession } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('checkpoints API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let contributor: GuestSession;
  let viewer: GuestSession;
  const placeId = uuidv7();
  const archivedPlaceId = uuidv7();
  const bearer = (s: GuestSession) => ({ authorization: `Bearer ${s.accessToken}` });

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-cp-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    // Synthetic test places (not real pilot data).
    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source, status) VALUES
       ($1, 'Checkpoint Test Hall', 'education', ST_SetSRID(ST_MakePoint(20.5, 10.5), 4326)::geography, 'map_pin', 'active'),
       ($2, 'Archived Hall', 'education', ST_SetSRID(ST_MakePoint(20.6, 10.6), 4326)::geography, 'map_pin', 'archived')`,
      [placeId, archivedPlaceId],
    );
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
    const guest = async () => (await inject({ method: 'POST', url: '/v1/auth/guest' })).json() as GuestSession;
    contributor = await guest();
    viewer = await guest();
    await pool.query(`UPDATE users SET role = 'contributor' WHERE id = $1`, [contributor.user.id]);
  });

  afterAll(async () => {
    await app?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const createCp = (session: GuestSession, payload: Record<string, unknown>, place = placeId) =>
    inject({ method: 'POST', url: `/v1/places/${place}/checkpoints`, headers: bearer(session), payload });

  it('creates a checkpoint and its floor from floorLevelIndex', async () => {
    const res = await createCp(contributor, { type: 'corridor', name: '-2 corridor', floorLevelIndex: -2, floorLabel: '-2. kat' });
    expect(res.statusCode).toBe(201);
    const cp = expectContract(Checkpoint, res.json());
    expect(cp).toMatchObject({ placeId, type: 'corridor', name: '-2 corridor', isPrimaryEntrance: false, onMainRoute: true, isFixture: false });
    const { rows } = await pool.query(`SELECT level_index, label FROM place_floors WHERE id = $1`, [cp.floorId]);
    expect(rows).toEqual([{ level_index: -2, label: '-2. kat' }]);

    // Same level again reuses the floor; without a label a new floor is named by its number.
    const again = expectContract(Checkpoint, (await createCp(contributor, { type: 'room', name: 'Room 19', floorLevelIndex: -2 })).json());
    expect(again.floorId).toBe(cp.floorId);
    const ground = expectContract(Checkpoint, (await createCp(contributor, { type: 'lobby', name: 'Lobby', floorLevelIndex: 0 })).json());
    const g = await pool.query(`SELECT label FROM place_floors WHERE id = $1`, [ground.floorId]);
    expect(g.rows[0].label).toBe('0');
  });

  it('stores an entrance location (lon/lat order) and allows one primary entrance', async () => {
    const res = await createCp(contributor, {
      type: 'entrance',
      name: 'Main entrance',
      isPrimaryEntrance: true,
      location: { lat: 10.5001, lon: 20.5002, accuracyM: 8 },
    });
    const cp = expectContract(Checkpoint, res.json());
    expect(cp.location).toEqual({ lat: 10.5001, lon: 20.5002 });
    expect(cp.locationAccuracyM).toBe(8);
    expect(cp.floorId).toBeNull();
    expectProblem(await createCp(contributor, { type: 'entrance', name: 'Second', isPrimaryEntrance: true }), 409, 'conflict');
    const notEntrance = expectProblem(await createCp(contributor, { type: 'lobby', name: 'X', isPrimaryEntrance: true }), 400, 'validation_failed');
    expect(notEntrance.errors?.[0]?.pointer).toBe('/body/isPrimaryEntrance');
  });

  it('lists active checkpoints', async () => {
    const res = await inject({ method: 'GET', url: `/v1/places/${placeId}/checkpoints`, headers: bearer(viewer) });
    const list = expectContract(CheckpointList, res.json());
    expect(list.items[0]!.isPrimaryEntrance).toBe(true);
    expect(list.items.map((c) => c.name)).toEqual(expect.arrayContaining(['-2 corridor', 'Room 19', 'Lobby', 'Main entrance']));
  });

  it('refuses viewers, unknown or inactive places and invalid bodies', async () => {
    expectProblem(await createCp(viewer, { type: 'room', name: 'X' }), 403, 'forbidden');
    expectProblem(await createCp(contributor, { type: 'room', name: 'X' }, uuidv7()), 404, 'not_found');
    expectProblem(await createCp(contributor, { type: 'room', name: 'X' }, archivedPlaceId), 409, 'conflict');
    const bad = expectProblem(await createCp(contributor, { type: 'balcony', name: '' }), 400, 'validation_failed');
    expect(bad.errors?.map((e) => e.pointer)).toEqual(expect.arrayContaining(['/body/type', '/body/name']));
    expectProblem(await createCp(contributor, { type: 'room', name: 'X', floorLevelIndex: 1.5 }), 400, 'validation_failed');
    expectProblem(
      await inject({ method: 'POST', url: `/v1/places/${placeId}/checkpoints`, payload: { type: 'room', name: 'X' } }),
      401,
      'unauthorized',
    );
  });

  it('connects two checkpoints of the place; duplicates and foreign checkpoints are refused', async () => {
    const list = expectContract(
      CheckpointList,
      (await inject({ method: 'GET', url: `/v1/places/${placeId}/checkpoints`, headers: bearer(viewer) })).json(),
    );
    const [a, b] = list.items;
    const connect = (session: GuestSession, payload: Record<string, unknown>) =>
      inject({ method: 'POST', url: `/v1/places/${placeId}/connections`, headers: bearer(session), payload });
    const res = await connect(contributor, { fromCheckpointId: a!.id, toCheckpointId: b!.id, mode: 'stairs' });
    expect(res.statusCode).toBe(201);
    expect(expectContract(CheckpointConnection, res.json())).toMatchObject({ mode: 'stairs', isBidirectional: true, note: null });
    expectProblem(await connect(contributor, { fromCheckpointId: a!.id, toCheckpointId: b!.id, mode: 'stairs' }), 409, 'conflict');
    expectProblem(await connect(contributor, { fromCheckpointId: a!.id, toCheckpointId: a!.id, mode: 'door' }), 400, 'validation_failed');
    expectProblem(await connect(contributor, { fromCheckpointId: a!.id, toCheckpointId: uuidv7(), mode: 'door' }), 404, 'not_found');
    expectProblem(await connect(viewer, { fromCheckpointId: a!.id, toCheckpointId: b!.id, mode: 'door' }), 403, 'forbidden');
    const all = expectContract(
      CheckpointConnectionList,
      (await inject({ method: 'GET', url: `/v1/places/${placeId}/connections`, headers: bearer(viewer) })).json(),
    );
    expect(all.items).toHaveLength(1);
  });
});
