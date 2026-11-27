/**
 * Measurements (P04-T10) and verifications (P03-T11) against the real test database: who may add
 * them, quantity/unit rules, the verification_level the API maintains (06 §4.6), and that the
 * engine sees them in place facts. Every response is validated against the contract.
 * Drops and recreates the TEST database schema.
 */
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { GuestSession, Measurement, Observation, PlaceDetail, PublishScanResponse, ScanCreated, VerificationRecorded } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { stableUuid } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { seedDatabase } from '../../src/seed/seed.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;
const REAL = { key: 'facts-api-test', lat: 12.5, lon: 22.25 };
const REAL_ID = stableUuid(`place:${REAL.key}`);
const REAL_E1 = stableUuid(`checkpoint:${REAL.key}:E1`);
const attestation = { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true };

describe.skipIf(!url)('Measurements and verifications API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must be a test database');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-facts-api-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    const pilotFile = join(dir, 'pilot.json');
    await writeFile(
      pilotFile,
      JSON.stringify({
        places: [
          {
            key: REAL.key,
            name: 'Facts API Test Building',
            category: 'education',
            location: { lat: REAL.lat, lon: REAL.lon },
            floors: [{ levelIndex: 0, label: 'Ground' }],
            checkpoints: [{ key: 'E1', type: 'entrance', name: 'Main door', isPrimaryEntrance: true, levelIndex: 0 }],
          },
        ],
      }),
    );
    await seedDatabase(pool, { appEnv: 'test', pilotFile });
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
  });

  afterAll(async () => {
    await app?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const bearer = (t: string) => ({ authorization: `Bearer ${t}` });
  async function guest(): Promise<GuestSession> {
    return expectContract(GuestSession, (await inject({ method: 'POST', url: '/v1/auth/guest', payload: {} })).json());
  }
  async function withRole(role: string): Promise<GuestSession> {
    const g = await guest();
    await pool.query(`UPDATE users SET role = $2 WHERE id = $1`, [g.user.id, role]);
    return g;
  }
  /** A manual door observation at E1, confirmed by its author; published unless `draft`. */
  async function doorObservation(author: GuestSession, draft = false): Promise<{ id: string; scanId: string }> {
    const scan = await inject({ method: 'POST', url: '/v1/scans', headers: bearer(author.accessToken), payload: { deviceTier: 'ar', appVersion: '0.2.0', placeId: REAL_ID, checkpointId: REAL_E1 } });
    const scanId = expectContract(ScanCreated, scan.json()).id;
    const res = await inject({
      method: 'POST',
      url: `/v1/scans/${scanId}/observations`,
      headers: bearer(author.accessToken),
      payload: { featureType: 'door', attributes: { doorOperation: 'manual_swing' }, placeId: REAL_ID, checkpointId: REAL_E1 },
    });
    expect(res.statusCode).toBe(201);
    const obs = expectContract(Observation, res.json());
    if (!draft) {
      const pub = expectContract(
        PublishScanResponse,
        (await inject({ method: 'POST', url: `/v1/scans/${scanId}/publish`, headers: bearer(author.accessToken), payload: { observationIds: [obs.id], attestation } })).json(),
      );
      expect(pub.published).toEqual([obs.id]);
    }
    return { id: obs.id, scanId };
  }
  const measure = (token: string, id: string, payload: object) =>
    inject({ method: 'POST', url: `/v1/observations/${id}/measurements`, headers: bearer(token), payload });
  const verify = (token: string, id: string, payload: object) =>
    inject({ method: 'POST', url: `/v1/observations/${id}/verifications`, headers: bearer(token), payload });
  async function placeFacts(token: string) {
    const detail = expectContract(PlaceDetail, (await inject({ method: 'GET', url: `/v1/places/${REAL_ID}`, headers: bearer(token) })).json());
    return detail.facts ?? [];
  }

  it('measurements: owner of a draft, contributors on published ones; quantity, unit and time rules', async () => {
    const author = await withRole('contributor');
    const other = await withRole('contributor');
    const viewer = await guest();

    const draft = await doorObservation(author, true);
    expectProblem(await measure(other.accessToken, draft.id, { quantity: 'clear_width', value: 80, unit: 'cm', method: 'tape_measure' }), 404, 'not_found');
    const onDraft = expectContract(Measurement, (await measure(author.accessToken, draft.id, { quantity: 'clear_width', value: 79, unit: 'cm', method: 'tape_measure', uncertainty: 1 })).json());
    expect(onDraft).toMatchObject({ observationId: draft.id, value: 79, uncertainty: 1, usedForResults: true });

    const door = await doorObservation(author);
    const res = await measure(author.accessToken, door.id, { quantity: 'clear_width', value: 82, unit: 'cm', method: 'tape_measure', deviceModel: 'iPhone14,5' });
    expect(res.statusCode).toBe(201);
    expect(expectContract(Measurement, res.json())).toMatchObject({ quantity: 'clear_width', value: 82, unit: 'cm', uncertainty: null, usedForResults: true });
    const estimate = expectContract(Measurement, (await measure(other.accessToken, door.id, { quantity: 'clear_width', value: 95, unit: 'cm', method: 'visual_estimate' })).json());
    expect(estimate.usedForResults).toBe(false);
    const row = await pool.query(`SELECT measured_by, device_model FROM measurements WHERE id = $1`, [estimate.id]);
    expect(row.rows[0]).toMatchObject({ measured_by: other.user.id, device_model: null });

    expectProblem(await measure(viewer.accessToken, door.id, { quantity: 'clear_width', value: 82, unit: 'cm', method: 'tape_measure' }), 403, 'forbidden');
    expectProblem(await measure(author.accessToken, door.id, { quantity: 'slope', value: 5, unit: 'percent', method: 'digital_level' }), 400, 'validation_failed');
    expectProblem(await measure(author.accessToken, door.id, { quantity: 'clear_width', value: 82, unit: 'percent', method: 'tape_measure' }), 400, 'validation_failed');
    expectProblem(await measure(author.accessToken, door.id, { quantity: 'clear_width', value: -1, unit: 'cm', method: 'tape_measure' }), 400, 'validation_failed');
    expectProblem(
      await measure(author.accessToken, door.id, { quantity: 'clear_width', value: 82, unit: 'cm', method: 'tape_measure', measuredAt: new Date(Date.now() + 3_600_000).toISOString() }),
      400,
      'validation_failed',
    );
    expectProblem(await measure(author.accessToken, '01a21e50-0000-7000-8000-000000000000', { quantity: 'clear_width', value: 82, unit: 'cm', method: 'tape_measure' }), 404, 'not_found');

    // The engine uses the tape measurements (79 is on a draft, so only 82) and ignores the estimate.
    const width = (await placeFacts(viewer.accessToken)).find((f) => f.key === 'door.clear_width_cm');
    expect(width).toMatchObject({ state: 'known', value: 82, unit: 'cm', checkpointId: REAL_E1 });
  });

  it('verifications: independent contributors only, one verdict each, level maintained by the API', async () => {
    const author = await withRole('contributor');
    const second = await withRole('contributor');
    const pro = await withRole('verifier');
    const viewer = await guest();
    const door = await doorObservation(author);
    const level = async () => (await pool.query(`SELECT verification_level FROM observations WHERE id = $1`, [door.id])).rows[0].verification_level;
    expect(await level()).toBe('contributor_confirmed');

    expectProblem(await verify(viewer.accessToken, door.id, { verdict: 'confirm' }), 403, 'forbidden');
    expectProblem(await verify(author.accessToken, door.id, { verdict: 'confirm' }), 403, 'forbidden');
    expectProblem(await verify(second.accessToken, door.id, { verdict: 'resolved' }), 400, 'validation_failed');
    expectProblem(await verify(second.accessToken, door.id, { verdict: 'confirm', evidenceMediaId: '01a21e50-0000-7000-8000-000000000001' }), 404, 'not_found');

    const disputed = expectContract(VerificationRecorded, (await verify(second.accessToken, door.id, { verdict: 'dispute', comment: 'It is a sliding door.' })).json());
    expect(disputed).toMatchObject({ verdict: 'dispute', verificationLevel: 'contributor_confirmed' });
    expect(await level()).toBe('contributor_confirmed');
    // A dispute at the same tier makes the categorical fact conflicting (08 §6.4 rule 4).
    expect((await placeFacts(viewer.accessToken)).find((f) => f.key.endsWith('door.operation'))?.state).toBe('conflicting');

    const confirmed = expectContract(VerificationRecorded, (await verify(second.accessToken, door.id, { verdict: 'confirm' })).json());
    expect(confirmed.verificationLevel).toBe('community_corroborated');
    expect(await level()).toBe('community_corroborated');
    expectProblem(await verify(second.accessToken, door.id, { verdict: 'confirm' }), 409, 'conflict');

    const professional = expectContract(VerificationRecorded, (await verify(pro.accessToken, door.id, { verdict: 'confirm' })).json());
    expect(professional.verificationLevel).toBe('professionally_verified');
    const op = (await placeFacts(viewer.accessToken)).find((f) => f.key.endsWith('door.operation'));
    expect(op).toMatchObject({ state: 'known', value: 'manual_swing', tier: 4 });

    // Drafts cannot be verified; nor can an observation from the verifier's own scan.
    const draft = await doorObservation(author, true);
    expectProblem(await verify(second.accessToken, draft.id, { verdict: 'confirm' }), 404, 'not_found');
    const ownScan = await doorObservation(second);
    await pool.query(`UPDATE observations SET created_by = $2, confirmed_by = $2 WHERE id = $1`, [ownScan.id, author.user.id]);
    expectProblem(await verify(second.accessToken, ownScan.id, { verdict: 'confirm' }), 403, 'forbidden');
  });
});
