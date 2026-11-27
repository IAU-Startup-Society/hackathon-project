/**
 * ADR-014 / 10 §4: needs profiles are never logged. Starts the real API as a separate process with
 * LOG_LEVEL=trace (the most verbose setting), sends profiles carrying canary values to every endpoint
 * that accepts one (valid and invalid), and asserts that none of the canaries reach stdout/stderr.
 */
import { type ChildProcess, spawn } from 'node:child_process';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { profileFromTemplate } from '@accesslens/engine';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { stableUuid } from '../../src/common/ids.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { FX01 } from '../../src/seed/fixtures.js';
import { seedDatabase } from '../../src/seed/seed.js';

const url = process.env.TEST_DATABASE_URL;
/** Outside every session's port range (PARALLEL-WORK §6). */
const PORT = 33_391;
const BASE = `http://127.0.0.1:${PORT}/v1`;
const CANARY_TEMPLATE = 'zz-canary-template-41f7';
const CANARY_WIDTH = 87.65;
const CANARY_VERSION = 'canary-catalog-9c2e';

describe.skipIf(!url)('profiles never reach the logs (e2e, real process)', () => {
  let child: ChildProcess;
  let output = '';
  let dir: string;
  let pool: pg.Pool;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-log-'));
    const pilotFile = join(dir, 'pilot.json');
    await writeFile(pilotFile, JSON.stringify({ places: [{ key: 'log-test', name: 'Log Test Building', category: 'office', location: { lat: 11, lon: 21 }, checkpoints: [] }] }));
    await seedDatabase(pool, { appEnv: 'test', pilotFile });

    child = spawn(process.execPath, ['--import', '@swc-node/register/esm-register', 'src/main.ts'], {
      cwd: process.cwd(),
      env: {
        PATH: process.env.PATH ?? '',
        APP_ENV: 'test',
        PORT: String(PORT),
        HOST: '127.0.0.1',
        DATABASE_URL: url!,
        JWT_ACCESS_SECRET: 'log-test-secret-'.repeat(3),
        STORAGE_LOCAL_DIR: join(dir, 'storage'),
        AI_PROVIDER: 'fixture',
        LOG_LEVEL: 'trace',
        LOG_PRETTY: 'false',
        RATE_LIMIT_PER_MINUTE: '10000',
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    child.stdout!.on('data', (b: Buffer) => (output += b.toString()));
    child.stderr!.on('data', (b: Buffer) => (output += b.toString()));
    const started = Date.now();
    while (!output.includes('AccessLens API listening')) {
      if (child.exitCode !== null) throw new Error(`API exited early:\n${output}`);
      if (Date.now() - started > 45_000) throw new Error(`API did not start:\n${output}`);
      await new Promise((r) => setTimeout(r, 100));
    }
  }, 60_000);

  afterAll(async () => {
    child?.kill('SIGTERM');
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  it('valid and invalid profile bodies leave no trace in trace-level logs', async () => {
    const guest = (await (await fetch(`${BASE}/auth/guest`, { method: 'POST' })).json()) as { accessToken: string };
    const headers = { authorization: `Bearer ${guest.accessToken}`, 'content-type': 'application/json' };
    const base = profileFromTemplate('manual_wheelchair')!;
    const profile = { ...base, templateKey: CANARY_TEMPLATE, parameters: { ...base.parameters, aidClearWidthCm: CANARY_WIDTH } };
    const fx = stableUuid(`place:${FX01.key}`);
    const send = (path: string, body: unknown) => fetch(`${BASE}${path}`, { method: 'POST', headers, body: JSON.stringify(body) });

    const statuses = [
      (await send('/suitability/evaluate', { placeIds: [fx], profile })).status,
      (await send('/places/query', { area: { bbox: { minLon: 20, minLat: 10, maxLon: 30, maxLat: 45 } }, profile })).status,
      (await send('/suitability/evaluate', { placeIds: [fx], profile: { ...profile, catalogVersion: CANARY_VERSION } })).status,
      (await send('/suitability/evaluate', { placeIds: [fx], profile: { ...profile, parameters: { ...profile.parameters, aidClearWidthCm: -CANARY_WIDTH } } })).status,
      (await send('/places/query', { area: { bbox: { minLon: 20, minLat: 10, maxLon: 30, maxLat: 45 } }, profile: { ...profile, [CANARY_TEMPLATE]: true } })).status,
    ];
    expect(statuses).toEqual([200, 200, 400, 400, 400]);
    await new Promise((r) => setTimeout(r, 300)); // let the logger flush

    // Logging is really on: the request lines are there…
    expect(output).toContain('/v1/suitability/evaluate');
    expect(output).toContain('/v1/places/query');
    // …but no profile content.
    for (const canary of [CANARY_TEMPLATE, String(CANARY_WIDTH), CANARY_VERSION, 'aidClearWidthCm', 'maxRampSlopePercent', '"settings"']) {
      expect(output, `log contains ${canary}`).not.toContain(canary);
    }
  });
});
