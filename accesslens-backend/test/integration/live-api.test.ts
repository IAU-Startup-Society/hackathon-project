/**
 * Live 2.0 — `POST /v1/live/frames` over HTTP (fixture provider): auth, validation, contract shape, statelessness
 * (no scan/frame/analysis/observation/media rows), limits with Retry-After. Needs TEST_DATABASE_URL.
 */
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { GuestSession, LiveAnalysisResponse } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { expectContract, expectProblem, injector, multipart } from '../helpers.js';
import { jpegWithMetadata } from '../media-fixtures.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('Live API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let strict: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let injectStrict: ReturnType<typeof injector>;
  let frame: Buffer;

  const env = (over: Record<string, string> = {}) =>
    loadConfig({
      DATABASE_URL: url!,
      JWT_ACCESS_SECRET: 'integration-'.repeat(4),
      STORAGE_LOCAL_DIR: join(dir, 'storage'),
      RATE_LIMIT_PER_MINUTE: '10000',
      LOG_LEVEL: 'silent',
      APP_ENV: 'test',
      ...over,
    });

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must be a test database');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-live-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    frame = await jpegWithMetadata(768, 1024);
    app = await createApp(env());
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
    inject = injector(app);
    strict = await createApp(env({ LIVE_ANALYSES_PER_MINUTE: '1' }));
    await strict.init();
    await strict.getHttpAdapter().getInstance().ready();
    injectStrict = injector(strict);
  });

  afterAll(async () => {
    await app?.close();
    await strict?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const bearer = (t: string) => ({ authorization: `Bearer ${t}` });
  async function guest(i = inject): Promise<GuestSession> {
    const res = await i({ method: 'POST', url: '/v1/auth/guest', payload: {} });
    return expectContract(GuestSession, res.json());
  }
  const meta = (over: Record<string, unknown> = {}) =>
    JSON.stringify({
      frameId: uuidv7(),
      capturedAt: '2026-11-28T10:00:00.000Z',
      imageWidth: 768,
      imageHeight: 1024,
      needs: ['step_free_required'],
      localDetections: [{ trackRef: 't7', localLabel: 'chair', box: [0.4, 0.5, 0.6, 0.9], inEstimatedPath: true }],
      ...over,
    });
  function send(token: string | null, m = meta(), image = frame, i = inject) {
    const mp = multipart([
      { name: 'image', value: image, filename: 'live.jpg', contentType: 'image/jpeg' },
      { name: 'meta', value: m, contentType: 'application/json' },
    ]);
    return i({ method: 'POST', url: '/v1/live/frames', headers: { ...(token ? bearer(token) : {}), ...mp.headers }, payload: mp.payload });
  }
  const counts = async () =>
    (await pool.query<{ n: string }>(
      `SELECT (SELECT count(*) FROM scans) + (SELECT count(*) FROM scan_frames) + (SELECT count(*) FROM ai_analyses)
              + (SELECT count(*) FROM observations) + (SELECT count(*) FROM media_assets) AS n`,
    )).rows[0]!.n;

  it('returns a labelled, contract-valid fixture answer that echoes the frame and fuses the local track', async () => {
    const g = await guest();
    const before = await counts();
    const m = meta();
    const res = await send(g.accessToken, m);
    expect(res.statusCode).toBe(200);
    const body = expectContract(LiveAnalysisResponse, res.json());
    expect(body.frameId).toBe(JSON.parse(m).frameId);
    expect(body.isFixture).toBe(true);
    expect(body.provider).toBe('fixture');
    expect(body.observations[0]).toMatchObject({ trackRef: 't7', category: 'chair', pathRelation: 'in_walkway', verificationRequired: true });
    expect(body.notices).toContain('ABSENCE_NOT_DETERMINABLE');
    expect(body.notices).toContain('NO_MEASUREMENTS');
    // Stateless: nothing was stored.
    expect(await counts()).toBe(before);
  });

  it('requires auth', async () => {
    expectProblem(await send(null), 401, 'unauthorized');
  });

  it('validates meta and image', async () => {
    const g = await guest();
    expectProblem(await send(g.accessToken, meta({ imageWidth: 640 })), 400, 'validation_failed');
    expectProblem(await send(g.accessToken, meta({ localDetections: [{ trackRef: 'bad ref!', localLabel: 'chair', box: [0, 0, 1, 1] }] })), 400, 'validation_failed');
    expectProblem(await send(g.accessToken, meta(), Buffer.from('not a jpeg')), 415, 'unsupported_media_type');
    const big = await jpegWithMetadata(1536, 2048);
    expectProblem(await send(g.accessToken, meta({ imageWidth: 1024, imageHeight: 1024 }), big), 413, 'payload_too_large');
  });

  it('rate-limits per minute with Retry-After', async () => {
    const g = await guest(injectStrict);
    expect((await send(g.accessToken, meta(), frame, injectStrict)).statusCode).toBe(200);
    const res = await send(g.accessToken, meta(), frame, injectStrict);
    expectProblem(res, 429, 'rate_limited');
    expect(Number(res.headers['retry-after'])).toBeGreaterThan(0);
  });
});
