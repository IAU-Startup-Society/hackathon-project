/**
 * Phase 02 API against the real test database: keyframe persistence and hygiene, review
 * (confirm/correct/reject), manual entry, anchor records, publication rules, limits, deletion.
 * Every response is validated against the contract. Drops and recreates the TEST database schema.
 */
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import {
  AnchorRecorded,
  GuestSession,
  KeyframeAnalysisResponse,
  Observation,
  PublishScanResponse,
  ScanCreated,
  ScanDetail,
} from '@accesslens/contracts';
import pg from 'pg';
import sharp from 'sharp';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { AnalysisLimits } from '../../src/analysis/analysis-limits.js';
import { createApp } from '../../src/bootstrap.js';
import { stableUuid, uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { FX01 } from '../../src/seed/fixtures.js';
import { seedDatabase } from '../../src/seed/seed.js';
import { LocalStorageAdapter } from '../../src/storage/local-storage.adapter.js';
import { expectContract, expectProblem, injector, multipart } from '../helpers.js';
import { jpegWithMetadata } from '../media-fixtures.js';

const url = process.env.TEST_DATABASE_URL;
const REAL = { key: 'lens-test', lat: 11.5, lon: 21.25 };
const REAL_ID = stableUuid(`place:${REAL.key}`);
const REAL_E1 = stableUuid(`checkpoint:${REAL.key}:E1`);
const FX_ID = stableUuid(`place:${FX01.key}`);

describe.skipIf(!url)('Lens API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let strictApp: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let injectStrict: ReturnType<typeof injector>;
  let keyframe: Buffer;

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
    dir = await mkdtemp(join(tmpdir(), 'accesslens-lens-'));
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
            name: 'Lens Test Building',
            category: 'education',
            location: { lat: REAL.lat, lon: REAL.lon },
            floors: [{ levelIndex: 0, label: 'Ground' }],
            checkpoints: [
              { key: 'E1', type: 'entrance', name: 'Main door', isPrimaryEntrance: true, levelIndex: 0 },
              { key: 'L1', type: 'lobby', name: 'Lobby', levelIndex: 0 },
            ],
          },
        ],
      }),
    );
    await seedDatabase(pool, { appEnv: 'test', pilotFile });
    keyframe = await jpegWithMetadata(1440, 1920);
    app = await createApp(env());
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
    inject = injector(app);
    strictApp = await createApp(env({ ANALYSES_PER_MINUTE: '2' }));
    await strictApp.init();
    await strictApp.getHttpAdapter().getInstance().ready();
    injectStrict = injector(strictApp);
  });

  afterAll(async () => {
    await app?.close();
    await strictApp?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const bearer = (t: string) => ({ authorization: `Bearer ${t}` });
  async function guest(i = inject): Promise<GuestSession> {
    const res = await i({ method: 'POST', url: '/v1/auth/guest', payload: {} });
    return expectContract(GuestSession, res.json());
  }
  async function contributor(i = inject): Promise<GuestSession> {
    const g = await guest(i);
    await pool.query(`UPDATE users SET role = 'contributor' WHERE id = $1`, [g.user.id]);
    return g;
  }
  async function newScan(token: string, payload: object = { placeId: REAL_ID, checkpointId: REAL_E1 }, i = inject) {
    const res = await i({ method: 'POST', url: '/v1/scans', headers: bearer(token), payload: { deviceTier: 'ar', appVersion: '0.2.0', ...payload } });
    expect(res.statusCode).toBe(201);
    return expectContract(ScanCreated, res.json()).id;
  }
  const meta = (over: Record<string, unknown> = {}) =>
    JSON.stringify({
      clientFrameId: uuidv7(),
      capturedAt: '2026-11-27T10:04:51.120Z',
      orientation: 'right',
      imageWidth: 1440,
      imageHeight: 1920,
      sensorWidth: 1920,
      sensorHeight: 1440,
      cameraIntrinsics: [1430.1, 0, 961.4, 0, 1430.1, 723.9, 0, 0, 1],
      trackingState: 'normal',
      deviceLocation: { lat: 11.5, lon: 21.25, accuracyM: 12 },
      ...over,
    });
  async function analyze(token: string, scanId: string, m = meta(), i = inject) {
    const mp = multipart([
      { name: 'image', value: keyframe, filename: 'k.jpg', contentType: 'image/jpeg' },
      { name: 'meta', value: m },
    ]);
    return i({ method: 'POST', url: `/v1/scans/${scanId}/frames`, headers: { ...bearer(token), ...mp.headers }, payload: mp.payload });
  }
  const patch = (token: string, id: string, payload: object) =>
    inject({ method: 'PATCH', url: `/v1/observations/${id}`, headers: bearer(token), payload });
  const publish = (token: string, scanId: string, payload: object) =>
    inject({ method: 'POST', url: `/v1/scans/${scanId}/publish`, headers: bearer(token), payload });
  const attestation = { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true };

  it('accepts meta sent as an application/json part (contract encoding, Swift client)', async () => {
    const g = await guest();
    const scanId = await newScan(g.accessToken);
    const mp = multipart([
      { name: 'image', value: keyframe, filename: 'k.jpg', contentType: 'image/jpeg' },
      { name: 'meta', value: meta(), contentType: 'application/json' },
    ]);
    const res = await inject({ method: 'POST', url: `/v1/scans/${scanId}/frames`, headers: { ...bearer(g.accessToken), ...mp.headers }, payload: mp.payload });
    expect(res.statusCode).toBe(200);
  });

  it('stores the frame, a metadata-free private keyframe, the analysis and PRIVATE suggestions', async () => {
    const g = await guest();
    const scanId = await newScan(g.accessToken);
    const res = await analyze(g.accessToken, scanId);
    expect(res.statusCode).toBe(200);
    const body = expectContract(KeyframeAnalysisResponse, res.json());
    expect(body.provider).toBe('fixture');

    const frame = await pool.query(`SELECT * FROM scan_frames WHERE id = $1`, [body.frameId]);
    expect(frame.rows[0]).toMatchObject({ scan_id: scanId, orientation: 'right', tracking_state: 'normal', device_location: null });
    const media = await pool.query(`SELECT * FROM media_assets WHERE id = $1`, [frame.rows[0].media_asset_id]);
    expect(media.rows[0]).toMatchObject({ visibility: 'private', metadata_stripped: true, status: 'ready', kind: 'keyframe' });
    const bytes = await new LocalStorageAdapter(join(dir, 'storage')).get(media.rows[0].storage_key);
    expect((await sharp(bytes!).metadata()).exif).toBeUndefined();
    expect(bytes!.includes(Buffer.from('SecretCam'))).toBe(false);

    const analysis = await pool.query(`SELECT * FROM ai_analyses WHERE id = $1`, [body.analysisId]);
    expect(analysis.rows[0]).toMatchObject({ provider: 'fixture', is_fixture: true, status: 'succeeded', prompt_version: 'kf-2026.11-1' });
    const obs = await pool.query(`SELECT * FROM observations WHERE ai_analysis_id = $1 ORDER BY id`, [body.analysisId]);
    expect(obs.rows.map((r) => [r.id, r.visibility, r.review_state, r.origin, r.place_id, r.checkpoint_id])).toEqual(
      body.observations.map((o) => [o.id, 'private', 'suggested', 'ai_suggested', REAL_ID, REAL_E1]),
    );
    expect(obs.rows[0].ai_visibility).toBe(body.observations[0]!.visibility);

    const detail = expectContract(ScanDetail, (await inject({ method: 'GET', url: `/v1/scans/${scanId}`, headers: bearer(g.accessToken) })).json());
    expect(detail.frames).toHaveLength(1);
    expect(detail.frames[0]!.analyses[0]!.status).toBe('succeeded');
    expect(detail.observations.map((o) => o.id)).toEqual(body.observations.map((o) => o.id));
    const other = await guest();
    expectProblem(await inject({ method: 'GET', url: `/v1/scans/${scanId}`, headers: bearer(other.accessToken) }), 404, 'not_found');
  });

  it('confirm / correct / reject with owner-only access and human-only answers', async () => {
    const g = await guest();
    const scanId = await newScan(g.accessToken);
    const body = expectContract(KeyframeAnalysisResponse, (await analyze(g.accessToken, scanId)).json());
    const [stairs, door] = body.observations;

    const other = await guest();
    expectProblem(await patch(other.accessToken, stairs!.id, { action: 'confirm' }), 404, 'not_found');

    const confirmed = expectContract(Observation, (await patch(g.accessToken, stairs!.id, { action: 'confirm' })).json());
    expect(confirmed).toMatchObject({ reviewState: 'confirmed', publicationState: 'private', isFixture: true });

    const corrected = expectContract(
      Observation,
      (await patch(g.accessToken, door!.id, { action: 'confirm', attributes: { doorOperation: 'automatic_sliding' } })).json(),
    );
    expect(corrected.reviewState).toBe('corrected'); // a visual attribute changed

    const asEntrance = expectContract(
      Observation,
      (await patch(g.accessToken, door!.id, { action: 'correct', featureType: 'entrance', attributes: { stepFreeRoute: 'yes', via: 'level' } })).json(),
    );
    expect(asEntrance).toMatchObject({ featureType: 'entrance', reviewState: 'corrected', attributes: { stepFreeRoute: 'yes', via: 'level' } });

    const rejected = expectContract(Observation, (await patch(g.accessToken, stairs!.id, { action: 'reject' })).json());
    expect(rejected.reviewState).toBe('rejected');
    expectProblem(await patch(g.accessToken, door!.id, { action: 'correct' }), 400, 'validation_failed');
    expectProblem(await patch(g.accessToken, door!.id, { action: 'confirm', placeId: uuidv7() }), 404, 'not_found');
  });

  it('records diagnostic anchors (ar_session only) and reports the placement method', async () => {
    const g = await guest();
    const scanId = await newScan(g.accessToken);
    const body = expectContract(KeyframeAnalysisResponse, (await analyze(g.accessToken, scanId)).json());
    const id = body.observations[0]!.id;
    const transform = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.1, -0.4, -1.6, 1];
    const post = (payload: object, t = g.accessToken) =>
      inject({ method: 'POST', url: `/v1/observations/${id}/anchors`, headers: bearer(t), payload });
    const rec = await post({ frameKind: 'ar_session', frameRef: uuidv7(), transform, placementMethod: 'auto_raycast', trackingState: 'normal', deviceModel: 'iPhone14,5' });
    expect(rec.statusCode).toBe(201);
    expectContract(AnchorRecorded, rec.json());
    expectProblem(await post({ frameKind: 'ar_world_map', frameRef: 'x', transform, placementMethod: 'user_tap' }), 400, 'validation_failed');
    expectProblem(await post({ frameKind: 'ar_session', frameRef: 'x', transform: [1, 2], placementMethod: 'user_tap' }), 400, 'validation_failed');
    expectProblem(await post({ frameKind: 'ar_session', frameRef: 'x', transform, placementMethod: 'user_tap' }, (await guest()).accessToken), 404, 'not_found');
    const anchor = await pool.query(`SELECT uncertainty_m, placement_method FROM spatial_anchors WHERE observation_id = $1`, [id]);
    expect(anchor.rows).toEqual([{ uncertainty_m: null, placement_method: 'auto_raycast' }]);
    const detail = expectContract(ScanDetail, (await inject({ method: 'GET', url: `/v1/scans/${scanId}`, headers: bearer(g.accessToken) })).json());
    expect(detail.observations.find((o) => o.id === id)!.placementMethod).toBe('auto_raycast');
  });

  it('publishing: guests are refused; only reviewed, real, placed items are published', async () => {
    // Guest: saved privately, cannot publish.
    const g = await guest();
    const gScan = await newScan(g.accessToken);
    const gManual = expectContract(
      Observation,
      (await inject({ method: 'POST', url: `/v1/scans/${gScan}/observations`, headers: bearer(g.accessToken), payload: { featureType: 'step', attributes: { visibleStepCount: 1 } } })).json(),
    );
    expect(gManual).toMatchObject({ origin: 'manual', reviewState: 'confirmed', publicationState: 'private', placeId: REAL_ID });
    expectProblem(await publish(g.accessToken, gScan, { observationIds: [gManual.id], attestation }), 403, 'forbidden');

    // Contributor.
    const c = await contributor();
    const scanId = await newScan(c.accessToken);
    const analysis = expectContract(KeyframeAnalysisResponse, (await analyze(c.accessToken, scanId)).json());
    const [stairs, door] = analysis.observations;
    await patch(c.accessToken, stairs!.id, { action: 'confirm' }); // fixture-derived
    const manual = expectContract(
      Observation,
      (await inject({
        method: 'POST',
        url: `/v1/scans/${scanId}/observations`,
        headers: bearer(c.accessToken),
        payload: { featureType: 'entrance', attributes: { stepFreeRoute: 'no', visibleStepCount: 3 }, evidenceFrameId: analysis.frameId, bbox: [0.2, 0.3, 0.8, 0.9] },
      })).json(),
    );
    expect(manual.attributes).toEqual({ stepFreeRoute: 'no' }); // non-applicable key dropped
    expect(manual.regionSource).toBe('user');
    const mediaId = (await pool.query(`SELECT media_asset_id FROM scan_frames WHERE id = $1`, [analysis.frameId])).rows[0].media_asset_id;

    expectProblem(await publish(c.accessToken, scanId, { observationIds: [manual.id], attestation: { ...attestation, noIdentifiablePeople: false } }), 400, 'validation_failed');

    const res = expectContract(
      PublishScanResponse,
      (await publish(c.accessToken, scanId, { observationIds: [manual.id, stairs!.id, door!.id, uuidv7()], mediaIds: [mediaId], attestation })).json(),
    );
    expect(res.published).toEqual([manual.id]);
    expect(res.skipped).toEqual(
      expect.arrayContaining([
        { id: stairs!.id, code: 'fixture_data' },
        { id: door!.id, code: 'not_reviewed' },
        { id: expect.any(String), code: 'not_found' },
      ]),
    );
    expect(res.publishedMediaIds).toEqual([mediaId]);
    const row = (await pool.query(`SELECT * FROM observations WHERE id = $1`, [manual.id])).rows[0];
    expect(row).toMatchObject({ visibility: 'published', place_id: REAL_ID, checkpoint_id: REAL_E1, verification_level: 'contributor_confirmed' });
    expect(row.confirmed_by).toBe(c.user.id);
    const media = (await pool.query(`SELECT visibility, redaction_status FROM media_assets WHERE id = $1`, [mediaId])).rows[0];
    expect(media).toEqual({ visibility: 'public', redaction_status: 'reviewed' });
    expect((await pool.query(`SELECT status FROM scans WHERE id = $1`, [scanId])).rows[0].status).toBe('published');

    // Published rows are frozen for review.
    expectProblem(await patch(c.accessToken, manual.id, { action: 'reject' }), 409, 'stale_state');
    const again = expectContract(PublishScanResponse, (await publish(c.accessToken, scanId, { observationIds: [manual.id], attestation })).json());
    expect(again.skipped).toEqual([{ id: manual.id, code: 'already_published' }]);
  });

  it('fixture suggestions can be published to the fixture place only', async () => {
    const c = await contributor();
    const scanId = await newScan(c.accessToken, { placeId: FX_ID });
    const analysis = expectContract(KeyframeAnalysisResponse, (await analyze(c.accessToken, scanId)).json());
    const id = analysis.observations[0]!.id;
    await patch(c.accessToken, id, { action: 'confirm' });
    const res = expectContract(PublishScanResponse, (await publish(c.accessToken, scanId, { observationIds: [id], attestation })).json());
    expect(res.published).toEqual([id]);
  });

  it('a scan without a place: publish skips with no_place unless a place is given', async () => {
    const c = await contributor();
    const scanId = await newScan(c.accessToken, {});
    const m = expectContract(
      Observation,
      (await inject({ method: 'POST', url: `/v1/scans/${scanId}/observations`, headers: bearer(c.accessToken), payload: { featureType: 'door', attributes: { doorOperation: 'manual_swing' } } })).json(),
    );
    expect(m.placeId).toBeNull();
    const skip = expectContract(PublishScanResponse, (await publish(c.accessToken, scanId, { observationIds: [m.id], attestation })).json());
    expect(skip.skipped).toEqual([{ id: m.id, code: 'no_place' }]);
    const ok = expectContract(
      PublishScanResponse,
      (await publish(c.accessToken, scanId, { observationIds: [m.id], attestation, placeId: REAL_ID, checkpointId: REAL_E1 })).json(),
    );
    expect(ok.published).toEqual([m.id]);
  });

  it('per-minute analysis limit answers 429 with Retry-After', async () => {
    const g = await guest(injectStrict);
    const scanId = await newScan(g.accessToken, {}, injectStrict);
    expect((await analyze(g.accessToken, scanId, meta(), injectStrict)).statusCode).toBe(200);
    expect((await analyze(g.accessToken, scanId, meta(), injectStrict)).statusCode).toBe(200);
    const third = await analyze(g.accessToken, scanId, meta(), injectStrict);
    expectProblem(third, 429, 'rate_limited');
    expect(third.headers['retry-after']).toBe('60');
  });

  it('the global daily budget blocks paid analyses once the estimate reaches the cap', async () => {
    const limits = new AnalysisLimits(pool, env({ AI_DAILY_BUDGET_USD: '0.01' }));
    const g = await guest();
    const user = { id: g.user.id, role: 'viewer' as const };
    expect(await limits.check(user, { costsMoney: true })).toEqual({ ok: true });
    const scanId = await newScan(g.accessToken);
    const frame = expectContract(KeyframeAnalysisResponse, (await analyze(g.accessToken, scanId)).json()).frameId;
    await pool.query(
      `INSERT INTO ai_analyses (id, scan_frame_id, provider, model, prompt_version, schema_version, status, cost_estimate_micro_usd)
       VALUES ($1, $2, 'gemini', 'gemini-4-hydrogen', 'kf-2026.11-1', '1.0', 'succeeded', 10000)`,
      [uuidv7(), frame],
    );
    expect(await limits.check(user, { costsMoney: true })).toMatchObject({ ok: false, code: 'analysis_budget_exceeded' });
    expect(await limits.check(user, { costsMoney: false })).toEqual({ ok: true }); // fixture costs nothing
    await pool.query(`DELETE FROM ai_analyses WHERE provider = 'gemini'`);
  });

  it('DELETE /v1/scans/{id} removes private data now', async () => {
    const g = await guest();
    const scanId = await newScan(g.accessToken);
    const body = expectContract(KeyframeAnalysisResponse, (await analyze(g.accessToken, scanId)).json());
    const media = (await pool.query(`SELECT m.id, m.storage_key FROM scan_frames f JOIN media_assets m ON m.id = f.media_asset_id WHERE f.id = $1`, [body.frameId])).rows[0];
    expectProblem(await inject({ method: 'DELETE', url: `/v1/scans/${scanId}`, headers: bearer((await guest()).accessToken) }), 404, 'not_found');
    const del = await inject({ method: 'DELETE', url: `/v1/scans/${scanId}`, headers: bearer(g.accessToken) });
    expect(del.statusCode).toBe(204);
    expect((await pool.query(`SELECT count(*)::int AS n FROM observations WHERE scan_id = $1 OR id = ANY($2)`, [scanId, body.observations.map((o) => o.id)])).rows[0].n).toBe(0);
    expect((await pool.query(`SELECT status FROM media_assets WHERE id = $1`, [media.id])).rows[0].status).toBe('deleted');
    expect(await new LocalStorageAdapter(join(dir, 'storage')).get(media.storage_key)).toBeNull();
    expectProblem(await inject({ method: 'GET', url: `/v1/scans/${scanId}`, headers: bearer(g.accessToken) }), 404, 'not_found');
  });
});
