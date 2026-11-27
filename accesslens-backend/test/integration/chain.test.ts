/**
 * P05-T06 linear chain view against the real test database: BFS order from the primary entrance,
 * connection modes, per-checkpoint general facts and unreached checkpoints.
 */
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { CheckpointChain, GuestSession } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('chain API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let contributor: GuestSession;
  let viewer: GuestSession;
  const placeId = uuidv7();
  const emptyPlaceId = uuidv7();
  const bearer = (s: GuestSession) => ({ authorization: `Bearer ${s.accessToken}` });
  const cp: Record<string, string> = {};

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-chain-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    // Synthetic test places (not real pilot data).
    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source, status) VALUES
       ($1, 'Chain Test Hall', 'education', ST_SetSRID(ST_MakePoint(20.5, 10.5), 4326)::geography, 'map_pin', 'active'),
       ($2, 'No Entrance Hall', 'education', ST_SetSRID(ST_MakePoint(20.6, 10.6), 4326)::geography, 'map_pin', 'active')`,
      [placeId, emptyPlaceId],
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

    const create = async (key: string, payload: Record<string, unknown>, place = placeId) => {
      const res = await inject({ method: 'POST', url: `/v1/places/${place}/checkpoints`, headers: bearer(contributor), payload });
      expect(res.statusCode).toBe(201);
      cp[key] = res.json().id;
    };
    await create('side', { type: 'entrance', name: 'Side door', floorLevelIndex: 0, floorLabel: 'Ground' });
    await create('main', { type: 'entrance', name: 'Main entrance', isPrimaryEntrance: true, floorLevelIndex: 0, floorLabel: 'Ground' });
    await create('lobby', { type: 'lobby', name: 'Lobby', floorLevelIndex: 0 });
    await create('lift', { type: 'elevator', name: 'Lift', floorLevelIndex: 0 });
    await create('room', { type: 'room', name: 'Room 12', floorLevelIndex: 1, floorLabel: '1st floor' });
    await create('store', { type: 'room', name: 'Store room', floorLevelIndex: 1 });
    await create('lonely', { type: 'room', name: 'Lonely', floorLevelIndex: 0 }, emptyPlaceId);
    const connect = async (from: string, to: string, mode: string, isBidirectional = true) => {
      const res = await inject({
        method: 'POST',
        url: `/v1/places/${placeId}/connections`,
        headers: bearer(contributor),
        payload: { fromCheckpointId: cp[from], toCheckpointId: cp[to], mode, isBidirectional },
      });
      expect(res.statusCode).toBe(201);
    };
    await connect('lobby', 'main', 'door'); // reached backwards over a bidirectional link
    await connect('lobby', 'lift', 'walkway');
    await connect('lift', 'room', 'elevator');
    await connect('store', 'room', 'stairs', false); // one-way into Room 12: Store room stays unreached
    // A published, confirmed observation on the lift (general fact) and a private one (ignored).
    for (const visibility of ['published', 'private']) {
      await pool.query(
        `INSERT INTO observations (id, place_id, checkpoint_id, feature_type, attributes, attributes_schema_version, origin,
                                   review_state, visibility, verification_level, temporal_class, observed_at, created_by,
                                   confirmed_by, confirmed_at, published_at)
         VALUES ($1, $2, $3, 'elevator', '{"status": "working"}', '1.0', 'manual', 'confirmed', $4, 'contributor_confirmed',
                 'operational', now(), $5, $5, now(), $6)`,
        [uuidv7(), placeId, cp.lift, visibility, contributor.user.id, visibility === 'published' ? new Date() : null],
      );
    }
  });

  afterAll(async () => {
    await app?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const getChain = (place: string) => inject({ method: 'GET', url: `/v1/places/${place}/chain`, headers: bearer(viewer) });

  it('orders checkpoints breadth-first from the primary entrance with the connection mode used', async () => {
    const chain = expectContract(CheckpointChain, (await getChain(placeId)).json());
    expect(chain.startCheckpointId).toBe(cp.main);
    expect(chain.steps.map((s) => [s.position, s.checkpoint.name, s.via?.mode ?? null, s.floorLabel])).toEqual([
      [1, 'Main entrance', null, 'Ground'],
      [2, 'Lobby', 'door', 'Ground'],
      [3, 'Lift', 'walkway', 'Ground'],
      [4, 'Room 12', 'elevator', '1st floor'],
    ]);
    expect(chain.steps[3]!.via?.fromCheckpointId).toBe(cp.lift);
    expect(chain.unreached.map((u) => u.checkpoint.name).sort()).toEqual(['Side door', 'Store room']);
    expect(chain.isFixture).toBe(false);
  });

  it('attaches the general place-detail facts of each checkpoint, never invented ones', async () => {
    const chain = expectContract(CheckpointChain, (await getChain(placeId)).json());
    const detail = (await inject({ method: 'GET', url: `/v1/places/${placeId}`, headers: bearer(viewer) })).json();
    const liftFacts = chain.steps.find((s) => s.checkpoint.id === cp.lift)!.facts;
    expect(liftFacts.length).toBeGreaterThan(0);
    expect(liftFacts).toEqual(detail.facts.filter((f: { checkpointId: string }) => f.checkpointId === cp.lift));
    expect(liftFacts.every((f) => f.observationIds.length === 1)).toBe(true); // the private observation is not used
    for (const s of chain.steps.filter((s) => s.checkpoint.id !== cp.lift)) expect(s.facts).toEqual([]);
  });

  it('has no steps without an entrance and 404s for unknown places', async () => {
    const chain = expectContract(CheckpointChain, (await getChain(emptyPlaceId)).json());
    expect(chain).toMatchObject({ startCheckpointId: null, steps: [] });
    expect(chain.unreached.map((u) => u.checkpoint.name)).toEqual(['Lonely']);
    expectProblem(await getChain(uuidv7()), 404, 'not_found');
    expectProblem(await inject({ method: 'GET', url: `/v1/places/${placeId}/chain` }), 401, 'unauthorized');
  });
});
