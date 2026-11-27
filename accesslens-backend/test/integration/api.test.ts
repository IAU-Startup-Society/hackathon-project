/**
 * End-to-end API tests against the real PostgreSQL 18 + PostGIS test database
 * (TEST_DATABASE_URL → accesslens_test on 5433). Every response is validated against the
 * contract zod schemas (expectContract: parses AND has no extra fields).
 */
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import {
  GuestSession,
  KEYFRAME_MAX_BYTES,
  KeyframeAnalysisResponse,
  PlaceDetail,
  PlaceList,
  RedeemInviteResponse,
  ScanCreated,
  TokenPair,
  User,
} from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { hashInviteCode } from '../../src/auth/invite-code.js';
import { createApp } from '../../src/bootstrap.js';
import { stableUuid, uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { FX01 } from '../../src/seed/fixtures.js';
import { seedDatabase } from '../../src/seed/seed.js';
import { expectContract, expectProblem, fakeJpeg, injector, multipart } from '../helpers.js';
import { jpegWithMetadata } from '../media-fixtures.js';

const url = process.env.TEST_DATABASE_URL;

// A non-fixture test place, clearly synthetic, far from FX-01 (not real pilot data).
const PILOT = { key: 'api-test', lat: 10.5, lon: 20.25 };
const PILOT_ID = stableUuid(`place:${PILOT.key}`);
const FX_ID = stableUuid(`place:${FX01.key}`);

describe.skipIf(!url)('API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let prodApp: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let injectProd: ReturnType<typeof injector>;

  const baseEnv = () => ({
    DATABASE_URL: url!,
    JWT_ACCESS_SECRET: 'integration-'.repeat(4),
    STORAGE_LOCAL_DIR: join(dir, 'storage'),
    RATE_LIMIT_PER_MINUTE: '10000',
    LOG_LEVEL: 'silent',
  });

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-api-'));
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
            key: PILOT.key,
            name: 'API Test Building',
            category: 'government',
            location: { lat: PILOT.lat, lon: PILOT.lon },
            floors: [{ levelIndex: 0, label: 'Ground' }],
            checkpoints: [
              { key: 'L1', type: 'lobby', name: 'A lobby', levelIndex: 0 },
              { key: 'E2', type: 'entrance', name: 'B side door', levelIndex: 0 },
              { key: 'E1', type: 'entrance', name: 'Z front door', isPrimaryEntrance: true, levelIndex: 0, location: { lat: 10.5001, lon: 20.25 } },
            ],
          },
        ],
      }),
    );
    await seedDatabase(pool, { appEnv: 'test', pilotFile });

    app = await createApp(loadConfig({ ...baseEnv(), APP_ENV: 'test' }));
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
    inject = injector(app);

    prodApp = await createApp(
      // GEMINI_BASE_URL points at a closed local port: tests never reach Google.
      loadConfig({ ...baseEnv(), APP_ENV: 'production', AI_PROVIDER: 'gemini', GEMINI_API_KEY: 'dummy-not-used', GEMINI_BASE_URL: 'http://127.0.0.1:9' }),
    );
    await prodApp.init();
    await prodApp.getHttpAdapter().getInstance().ready();
    injectProd = injector(prodApp);
  });

  afterAll(async () => {
    await app?.close();
    await prodApp?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  async function guest(i = inject): Promise<GuestSession> {
    const res = await i({ method: 'POST', url: '/v1/auth/guest', payload: { clientLabel: 'vitest' } });
    expect(res.statusCode).toBe(201);
    return expectContract(GuestSession, res.json());
  }
  const bearer = (token: string) => ({ authorization: `Bearer ${token}` });

  // ── auth ───────────────────────────────────────────────────────────────────

  describe('auth', () => {
    it('creates a guest session (with or without a body) and stores only hashes', async () => {
      const g = await guest();
      expect(g.user).toEqual({ id: g.user.id, kind: 'guest', role: 'viewer', displayHandle: null });
      const bare = await inject({ method: 'POST', url: '/v1/auth/guest' });
      expect(bare.statusCode).toBe(201);
      expectContract(GuestSession, bare.json());
      const { rows } = await pool.query(
        `SELECT client_label, length(refresh_token_hash) AS len FROM auth_sessions WHERE user_id = $1`,
        [g.user.id],
      );
      expect(rows).toEqual([{ client_label: 'vitest', len: 32 }]);
      const all = await pool.query(`SELECT count(*)::int AS n FROM auth_sessions WHERE refresh_token_hash = $1`, [
        Buffer.from(g.refreshToken),
      ]);
      expect(all.rows[0].n).toBe(0);
    });

    it('rejects an invalid clientLabel with a /body pointer', async () => {
      const body = expectProblem(
        await inject({ method: 'POST', url: '/v1/auth/guest', payload: { clientLabel: '' } }),
        400,
        'validation_failed',
      );
      expect(body.errors).toEqual([{ pointer: '/body/clientLabel', message: expect.any(String) }]);
    });

    it('GET /v1/me returns the caller', async () => {
      const g = await guest();
      const res = await inject({ method: 'GET', url: '/v1/me', headers: bearer(g.accessToken) });
      expect(res.statusCode).toBe(200);
      expect(expectContract(User, res.json())).toEqual(g.user);
    });

    it('rotates refresh tokens; reuse of a rotated token revokes the whole family', async () => {
      const g = await guest();
      const r1 = await inject({ method: 'POST', url: '/v1/auth/refresh', payload: { refreshToken: g.refreshToken } });
      expect(r1.statusCode).toBe(200);
      const pair1 = expectContract(TokenPair, r1.json());
      expect(pair1.refreshToken).not.toBe(g.refreshToken);

      const r2 = await inject({ method: 'POST', url: '/v1/auth/refresh', payload: { refreshToken: pair1.refreshToken } });
      const pair2 = expectContract(TokenPair, r2.json());
      // Access tokens of rotated (not revoked) sessions stay valid until they expire.
      for (const t of [g.accessToken, pair1.accessToken, pair2.accessToken]) {
        expect((await inject({ method: 'GET', url: '/v1/me', headers: bearer(t) })).statusCode).toBe(200);
      }

      // Reuse of the first, already-rotated token.
      expectProblem(
        await inject({ method: 'POST', url: '/v1/auth/refresh', payload: { refreshToken: g.refreshToken } }),
        401,
        'unauthorized',
      );
      // The whole family is revoked: the latest refresh token and every access token stop working.
      expectProblem(
        await inject({ method: 'POST', url: '/v1/auth/refresh', payload: { refreshToken: pair2.refreshToken } }),
        401,
        'unauthorized',
      );
      for (const t of [g.accessToken, pair1.accessToken, pair2.accessToken]) {
        expectProblem(await inject({ method: 'GET', url: '/v1/me', headers: bearer(t) }), 401, 'unauthorized');
      }
      const { rows } = await pool.query(
        `SELECT count(*)::int AS n, count(revoked_at)::int AS revoked FROM auth_sessions WHERE user_id = $1`,
        [g.user.id],
      );
      expect(rows[0]).toEqual({ n: 3, revoked: 3 });
    });

    it('rejects unknown and expired refresh tokens', async () => {
      expectProblem(
        await inject({ method: 'POST', url: '/v1/auth/refresh', payload: { refreshToken: 'nope' } }),
        401,
        'unauthorized',
      );
      const g = await guest();
      await pool.query(`UPDATE auth_sessions SET expires_at = now() - interval '1 second' WHERE user_id = $1`, [g.user.id]);
      expectProblem(
        await inject({ method: 'POST', url: '/v1/auth/refresh', payload: { refreshToken: g.refreshToken } }),
        401,
        'unauthorized',
      );
      // The access token's session expired too.
      expectProblem(await inject({ method: 'GET', url: '/v1/me', headers: bearer(g.accessToken) }), 401, 'unauthorized');
    });

    describe('invite redemption', () => {
      async function invite(code: string, opts: { role?: string; maxUses?: number; expired?: boolean } = {}) {
        await pool.query(
          `INSERT INTO invite_codes (id, code_hash, role_granted, max_uses, expires_at)
           VALUES ($1, $2, $3, $4, now() + ($5 || ' hours')::interval)`,
          [uuidv7(), hashInviteCode(code), opts.role ?? 'contributor', opts.maxUses ?? 1, opts.expired ? '-1' : '24'],
        );
      }
      const redeem = (token: string, code: string, displayHandle: string) =>
        inject({ method: 'POST', url: '/v1/auth/invite/redeem', headers: bearer(token), payload: { code, displayHandle } });

      it('upgrades the caller to contributor; codes are case/hyphen-insensitive; uses are counted', async () => {
        await invite('AL-ABCDE-FGHJK');
        const g = await guest();
        const res = await redeem(g.accessToken, 'al abcde fghjk', 'kampus-gonullu-1');
        expect(res.statusCode).toBe(200);
        const body = expectContract(RedeemInviteResponse, res.json());
        expect(body.user).toEqual({ id: g.user.id, kind: 'guest', role: 'contributor', displayHandle: 'kampus-gonullu-1' });
        const me = await inject({ method: 'GET', url: '/v1/me', headers: bearer(g.accessToken) });
        expect(me.json().role).toBe('contributor');
        const { rows } = await pool.query(`SELECT uses FROM invite_codes WHERE code_hash = $1`, [
          hashInviteCode('AL-ABCDE-FGHJK'),
        ]);
        expect(rows[0].uses).toBe(1);

        // Used up → 404, like an unknown code.
        const other = await guest();
        expectProblem(await redeem(other.accessToken, 'AL-ABCDE-FGHJK', 'someone-else'), 404, 'not_found');
      });

      it('unknown and expired codes are 404; a taken handle is 409; bad handles are 400', async () => {
        const g = await guest();
        expectProblem(await redeem(g.accessToken, 'AL-00000-00000', 'fresh-handle'), 404, 'not_found');
        await invite('AL-EXPRD-00001', { expired: true });
        expectProblem(await redeem(g.accessToken, 'AL-EXPRD-00001', 'fresh-handle'), 404, 'not_found');
        await invite('AL-TAKEN-00001');
        expectProblem(await redeem(g.accessToken, 'AL-TAKEN-00001', 'kampus-gonullu-1'), 409, 'conflict');
        const bad = expectProblem(await redeem(g.accessToken, 'AL-TAKEN-00001', 'Bad Handle'), 400, 'validation_failed');
        expect(bad.errors![0]!.pointer).toBe('/body/displayHandle');
        // The 409 did not consume the code.
        expect((await redeem(g.accessToken, 'AL-TAKEN-00001', 'fresh-handle')).statusCode).toBe(200);
      });

      it('never downgrades a role', async () => {
        await invite('AL-VERIF-00001', { role: 'verifier' });
        await invite('AL-CONTR-00002', { role: 'contributor' });
        const g = await guest();
        expect((await redeem(g.accessToken, 'AL-VERIF-00001', 'verifier-one')).json().user.role).toBe('verifier');
        expect((await redeem(g.accessToken, 'AL-CONTR-00002', 'verifier-one')).json().user.role).toBe('verifier');
      });

      it('needs a bearer token', async () => {
        expectProblem(
          await inject({ method: 'POST', url: '/v1/auth/invite/redeem', payload: { code: 'AL-X', displayHandle: 'abc' } }),
          401,
          'unauthorized',
        );
      });
    });
  });

  // ── places ─────────────────────────────────────────────────────────────────

  describe('places', () => {
    let token: string;
    beforeAll(async () => {
      token = (await guest()).accessToken;
    });
    const list = (qs: string, i = inject, t = token) =>
      i({ method: 'GET', url: `/v1/places?${qs}`, headers: bearer(t) });

    it('lists places in a bbox (longitude first) as a contract PlaceList', async () => {
      const res = await list('bbox=20,10,21,11');
      expect(res.statusCode).toBe(200);
      const body = expectContract(PlaceList, res.json());
      expect(body).toEqual({
        items: [
          {
            id: PILOT_ID,
            name: 'API Test Building',
            category: 'government',
            location: { lat: 10.5, lon: 20.25 },
            evidence: { publishedObservations: 0, checkpointsWithEvidence: 0, lastObservedAt: null },
            hasTour: false,
            isFixture: false,
          },
        ],
        truncated: false,
      });
    });

    it('swapping lat and lon finds nothing (no lat/lon mix-up)', async () => {
      const body = expectContract(PlaceList, (await list('bbox=10,20,11,21')).json());
      expect(body.items).toEqual([]);
    });

    it('includes points exactly on the bbox edges and excludes points just outside', async () => {
      const onEdge = expectContract(PlaceList, (await list(`bbox=${PILOT.lon},${PILOT.lat},21,11`)).json());
      expect(onEdge.items.map((p) => p.id)).toEqual([PILOT_ID]);
      const outside = expectContract(PlaceList, (await list(`bbox=20.2501,10,21,11`)).json());
      expect(outside.items).toEqual([]);
    });

    it('lists the FX-01 fixture with isFixture = true outside production', async () => {
      const body = expectContract(PlaceList, (await list('bbox=28,40,30,42')).json());
      expect(body.items).toEqual([expect.objectContaining({ id: FX_ID, isFixture: true })]);
    });

    it('filters by category, applies limit and reports truncation', async () => {
      const world = 'bbox=-180,-90,180,90';
      expect(expectContract(PlaceList, (await list(`${world}`)).json()).items).toHaveLength(2);
      expect(
        expectContract(PlaceList, (await list(`${world}&category=government`)).json()).items.map((p) => p.id),
      ).toEqual([PILOT_ID]);
      const limited = expectContract(PlaceList, (await list(`${world}&limit=1`)).json());
      expect(limited.items).toHaveLength(1);
      expect(limited.truncated).toBe(true);
    });

    it('rejects bad queries with /query pointers', async () => {
      const cases = ['bbox=30,40,29,41', 'bbox=1,2,3', 'bbox=0,0,1,1&limit=0', 'bbox=0,0,1,1&limit=501', 'bbox=0,0,1,1&category=casino', ''];
      for (const qs of cases) {
        const body = expectProblem(await list(qs), 400, 'validation_failed');
        expect(body.errors!.every((e) => e.pointer.startsWith('/query/'))).toBe(true);
      }
    });

    it('needs a bearer token', async () => {
      expectProblem(await inject({ method: 'GET', url: '/v1/places?bbox=0,0,1,1' }), 401, 'unauthorized');
    });

    it('returns a contract PlaceDetail with floors and checkpoints (primary entrance first)', async () => {
      const res = await inject({ method: 'GET', url: `/v1/places/${PILOT_ID}`, headers: bearer(token) });
      expect(res.statusCode).toBe(200);
      const d = expectContract(PlaceDetail, res.json());
      expect(d).toMatchObject({
        id: PILOT_ID,
        name: 'API Test Building',
        location: { lat: 10.5, lon: 20.25, accuracyM: null, source: 'map_pin' },
        addressText: null,
        status: 'active',
        isFixture: false,
        hasTour: false,
      });
      expect(d.floors).toEqual([{ id: stableUuid(`floor:${PILOT.key}:0`), levelIndex: 0, label: 'Ground' }]);
      expect(d.checkpoints.map((c) => c.name)).toEqual(['Z front door', 'B side door', 'A lobby']);
      expect(d.checkpoints[0]).toMatchObject({
        isPrimaryEntrance: true,
        location: { lat: 10.5001, lon: 20.25 },
        floorId: d.floors[0]!.id,
        placeId: PILOT_ID,
        isFixture: false,
      });
      expect(d.checkpoints[2]!.location).toBeNull();
    });

    it('FX-01 detail: every checkpoint is a fixture', async () => {
      const d = expectContract(
        PlaceDetail,
        (await inject({ method: 'GET', url: `/v1/places/${FX_ID}`, headers: bearer(token) })).json(),
      );
      expect(d.isFixture).toBe(true);
      expect(d.checkpoints).toHaveLength(FX01.checkpoints.length);
      expect(d.checkpoints.every((c) => c.isFixture)).toBe(true);
    });

    it('404 for unknown and hidden places, 400 /path pointer for a non-UUID id', async () => {
      expectProblem(await inject({ method: 'GET', url: `/v1/places/${uuidv7()}`, headers: bearer(token) }), 404, 'not_found');
      const bad = expectProblem(
        await inject({ method: 'GET', url: '/v1/places/not-a-uuid', headers: bearer(token) }),
        400,
        'validation_failed',
      );
      expect(bad.errors![0]!.pointer).toBe('/path/placeId');
      const hiddenId = uuidv7();
      await pool.query(
        `INSERT INTO places (id, name, category, location, location_source, status)
         VALUES ($1, 'Hidden', 'other', ST_SetSRID(ST_MakePoint(20.3, 10.6), 4326)::geography, 'manual', 'hidden')`,
        [hiddenId],
      );
      expectProblem(await inject({ method: 'GET', url: `/v1/places/${hiddenId}`, headers: bearer(token) }), 404, 'not_found');
      expect(expectContract(PlaceList, (await list('bbox=20,10,21,11')).json()).items.map((p) => p.id)).toEqual([PILOT_ID]);
    });

    it('production hides fixtures in list and detail', async () => {
      const t = (await guest(injectProd)).accessToken;
      const all = expectContract(PlaceList, (await list('bbox=-180,-90,180,90', injectProd, t)).json());
      expect(all.items.map((p) => p.id)).toEqual([PILOT_ID]);
      expectProblem(await injectProd({ method: 'GET', url: `/v1/places/${FX_ID}`, headers: bearer(t) }), 404, 'not_found');
    });
  });

  // ── scans and keyframe analysis ────────────────────────────────────────────

  describe('scans and fixture analysis', () => {
    let token: string;
    let scanId: string;
    const meta = (over: Record<string, unknown> = {}) =>
      JSON.stringify({
        clientFrameId: uuidv7(),
        capturedAt: '2026-11-27T10:04:51.120Z',
        orientation: 'right',
        imageWidth: 1440,
        imageHeight: 1920,
        checkpointTypeHint: 'entrance',
        ...over,
      });
    const frame = (id: string, parts: Parameters<typeof multipart>[0], t = token, i = inject) => {
      const mp = multipart(parts);
      return i({ method: 'POST', url: `/v1/scans/${id}/frames`, headers: { ...bearer(t), ...mp.headers }, payload: mp.payload });
    };
    // A real, decodable JPEG (Phase 02 re-encodes every keyframe with sharp); fakeJpeg only for header-level checks.
    let keyframe: Buffer;
    const image = (jpeg: Buffer = keyframe) => ({ name: 'image', value: jpeg, filename: 'k.jpg', contentType: 'image/jpeg' });

    beforeAll(async () => {
      keyframe = await jpegWithMetadata(1440, 1920);
      token = (await guest()).accessToken;
      const res = await inject({
        method: 'POST',
        url: '/v1/scans',
        headers: bearer(token),
        payload: { placeId: PILOT_ID, checkpointId: stableUuid(`checkpoint:${PILOT.key}:E1`), deviceTier: 'ar', appVersion: '0.1.0' },
      });
      expect(res.statusCode).toBe(201);
      const scan = expectContract(ScanCreated, res.json());
      scanId = scan.id;
      const retentionDays = (Date.parse(scan.retentionUntil) - Date.now()) / 86_400_000;
      expect(retentionDays).toBeGreaterThan(6.9);
      expect(retentionDays).toBeLessThanOrEqual(7);
    });

    it('validates the scan request and referenced place/checkpoint', async () => {
      const post = (payload: object) => inject({ method: 'POST', url: '/v1/scans', headers: bearer(token), payload });
      expectProblem(await post({ deviceTier: 'hologram', appVersion: '1' }), 400, 'validation_failed');
      expectProblem(await post({ placeId: uuidv7(), deviceTier: 'ar', appVersion: '1' }), 404, 'not_found');
      expectProblem(
        await post({ placeId: PILOT_ID, checkpointId: stableUuid(`checkpoint:${FX01.key}:E1`), deviceTier: 'ar', appVersion: '1' }),
        404,
        'not_found',
      );
      expectProblem(await inject({ method: 'POST', url: '/v1/scans', payload: { deviceTier: 'ar', appVersion: '1' } }), 401, 'unauthorized');
    });

    it('analyses a frame with the fixture provider and returns the frozen contract', async () => {
      const res = await frame(scanId, [image(), { name: 'meta', value: meta() }]);
      expect(res.statusCode).toBe(200);
      const body = expectContract(KeyframeAnalysisResponse, res.json());
      expect(body).toMatchObject({
        provider: 'fixture',
        isFixture: true,
        status: 'succeeded',
        promptVersion: 'kf-2026.11-1',
        schemaVersion: '1.0',
        notices: ['ABSENCE_NOT_DETERMINABLE', 'AI_SUGGESTIONS_NEED_CONFIRMATION'],
      });
      expect(body.observations.map((o) => o.featureType)).toEqual(['stairs', 'door']);
    });

    it('is idempotent per (scanId, clientFrameId)', async () => {
      const m = meta();
      const a = expectContract(KeyframeAnalysisResponse, (await frame(scanId, [image(), { name: 'meta', value: m }])).json());
      const b = expectContract(KeyframeAnalysisResponse, (await frame(scanId, [{ name: 'meta', value: m }, image()])).json());
      expect(b).toEqual(a);
    });

    it('other users and unknown scans get 404 (no existence leak)', async () => {
      const other = (await guest()).accessToken;
      expectProblem(await frame(scanId, [image(), { name: 'meta', value: meta() }], other), 404, 'not_found');
      expectProblem(await frame(uuidv7(), [image(), { name: 'meta', value: meta() }]), 404, 'not_found');
    });

    it('enforces media type and size limits', async () => {
      expectProblem(
        await inject({ method: 'POST', url: `/v1/scans/${scanId}/frames`, headers: bearer(token), payload: { meta: {} } }),
        415,
        'unsupported_media_type',
      );
      expectProblem(
        await frame(scanId, [{ ...image(), value: Buffer.from('not a jpeg at all') }, { name: 'meta', value: meta() }]),
        415,
        'unsupported_media_type',
      );
      expectProblem(
        await frame(scanId, [image(fakeJpeg(1440, 1920, KEYFRAME_MAX_BYTES)), { name: 'meta', value: meta() }]),
        413,
        'payload_too_large',
      );
      expectProblem(
        await frame(scanId, [image(fakeJpeg(3000, 4000)), { name: 'meta', value: meta({ imageWidth: 2000, imageHeight: 2000 }) }]),
        413,
        'payload_too_large',
      );
    });

    it('validates the multipart parts with /body pointers', async () => {
      const missingImage = expectProblem(await frame(scanId, [{ name: 'meta', value: meta() }]), 400, 'validation_failed');
      expect(missingImage.errors![0]!.pointer).toBe('/body/image');
      const missingMeta = expectProblem(await frame(scanId, [image()]), 400, 'validation_failed');
      expect(missingMeta.errors![0]!.pointer).toBe('/body/meta');
      const badMeta = expectProblem(
        await frame(scanId, [image(), { name: 'meta', value: meta({ orientation: 'sideways', clientFrameId: 'x' }) }]),
        400,
        'validation_failed',
      );
      expect(badMeta.errors!.map((e) => e.pointer).sort()).toEqual(['/body/meta/clientFrameId', '/body/meta/orientation']);
      const notJson = expectProblem(await frame(scanId, [image(), { name: 'meta', value: '{oops' }]), 400, 'validation_failed');
      expect(notJson.errors![0]!.pointer).toBe('/body/meta');
      const mismatch = expectProblem(
        await frame(scanId, [image(fakeJpeg(1920, 1440)), { name: 'meta', value: meta() }]),
        400,
        'validation_failed',
      );
      expect(mismatch.errors![0]!.pointer).toBe('/body/meta/imageWidth');
      const extra = expectProblem(
        await frame(scanId, [image(), { name: 'meta', value: meta() }, { name: 'profile', value: 'x' }]),
        400,
        'validation_failed',
      );
      expect(extra.errors![0]!.pointer).toBe('/body/profile');
    });

    it('with AI_PROVIDER=gemini and the provider unreachable, analysis is 503 analysis_provider_unavailable', async () => {
      const t = (await guest(injectProd)).accessToken;
      const scan = expectContract(
        ScanCreated,
        (await injectProd({ method: 'POST', url: '/v1/scans', headers: bearer(t), payload: { deviceTier: 'photo_only', appVersion: '1' } })).json(),
      );
      expectProblem(await frame(scan.id, [image(), { name: 'meta', value: meta() }], t, injectProd), 503, 'analysis_provider_unavailable');
      // Readiness only checks configuration (a key is set), never the network.
      const ready = await injectProd({ method: 'GET', url: '/v1/ready' });
      expect(ready.statusCode).toBe(200);
      expect(ready.json()).toEqual({
        status: 'ready',
        checks: { database: 'ok', storage: 'ok', aiProvider: 'ok' },
        aiProviderId: 'gemini',
      });
    });
  });

  it('GET /v1/ready is 200 with the database up', async () => {
    const res = await inject({ method: 'GET', url: '/v1/ready' });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({
      status: 'ready',
      checks: { database: 'ok', storage: 'ok', aiProvider: 'ok' },
      aiProviderId: 'fixture',
    });
  });
});
