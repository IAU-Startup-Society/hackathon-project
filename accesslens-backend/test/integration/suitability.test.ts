/**
 * Phase 03 API: catalog, personal suitability, viewport query, search and place facts, against the
 * TEST database. FX-01 uses the labelled fixture facts; "Suitability Test Building" (synthetic, not a
 * real place) gets published observations inserted the way Phase 02's publish stores them.
 */
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import {
  Catalog,
  EvaluateSuitabilityResponse,
  GuestSession,
  PlaceDetail,
  PlaceList,
  QueryPlacesResponse,
  Review,
  ReviewList,
  REASON_CODES,
  REQUIREMENT_IDS,
  SUITABILITY_STATUSES,
} from '@accesslens/contracts';
import * as engine from '@accesslens/engine';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { stableUuid, uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { FX01 } from '../../src/seed/fixtures.js';
import { seedDatabase } from '../../src/seed/seed.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;
const FX_ID = stableUuid(`place:${FX01.key}`);
const fxCp = (key: string) => stableUuid(`checkpoint:${FX01.key}:${key}`);
const REAL = { key: 'suitability-test', lat: 12.5, lon: 22.5 };
const REAL_ID = stableUuid(`place:${REAL.key}`);
const realCp = (key: string) => stableUuid(`checkpoint:${REAL.key}:${key}`);
const ASOF = '2026-11-27T12:00:00Z';

const template = (key: string, edits: { settings?: Record<string, string>; parameters?: Record<string, unknown> } = {}) => {
  const p = engine.profileFromTemplate(key)!;
  return { ...p, settings: { ...p.settings, ...edits.settings }, parameters: { ...p.parameters, ...edits.parameters } };
};

describe.skipIf(!url)('suitability API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let prodApp: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let injectProd: ReturnType<typeof injector>;
  let token: string;
  let prodToken: string;

  const env = () => ({ DATABASE_URL: url!, JWT_ACCESS_SECRET: 'integration-'.repeat(4), STORAGE_LOCAL_DIR: join(dir, 'storage'), RATE_LIMIT_PER_MINUTE: '10000', LOG_LEVEL: 'silent' });
  const auth = (t: string) => ({ authorization: `Bearer ${t}` });
  const post = (path: string, payload: unknown, i = inject, t = token) => i({ method: 'POST', url: path, payload: payload as object, headers: auth(t) });
  const get = (path: string, i = inject, t = token) => i({ method: 'GET', url: path, headers: auth(t) });
  const evaluate = async (placeIds: string[], profile: unknown) => {
    const res = await post('/v1/suitability/evaluate', { placeIds, profile, asOf: ASOF });
    expect(res.statusCode, res.body).toBe(200);
    return expectContract(EvaluateSuitabilityResponse, res.json());
  };

  async function publish(checkpoint: string | null, featureType: string, attributes: object, opts: { measurements?: object[]; review?: string; visibility?: string; origin?: string } = {}) {
    const id = uuidv7();
    const [userId] = (await pool.query(`SELECT id FROM users WHERE role = 'contributor' LIMIT 1`)).rows.map((r) => r.id as string);
    const visibility = opts.visibility ?? 'published';
    await pool.query(
      `INSERT INTO observations (id, place_id, checkpoint_id, feature_type, attributes, attributes_schema_version, origin, review_state, visibility,
                                 verification_level, temporal_class, observed_at, created_by, confirmed_by, confirmed_at, published_at)
       VALUES ($1, $2, $3, $4, $5::jsonb, '1.0', $6, $7, $8, 'contributor_confirmed', $9, '2026-11-25T10:00:00Z', $10,
               CASE WHEN $7 = 'suggested' THEN NULL ELSE $10::uuid END, now(), CASE WHEN $8 = 'published' THEN now() END)`,
      [id, REAL_ID, checkpoint, featureType, JSON.stringify(attributes), opts.origin ?? 'manual', opts.review ?? 'confirmed', visibility,
       featureType === 'route_check' ? 'route_check' : 'structural', userId],
    );
    for (const m of opts.measurements ?? []) {
      const mm = m as { quantity: string; value: number; unit: string; method: string; uncertainty?: number };
      await pool.query(
        `INSERT INTO measurements (id, observation_id, quantity, value, unit, method, uncertainty, measured_at) VALUES ($1, $2, $3, $4, $5, $6, $7, '2026-11-25T10:00:00Z')`,
        [uuidv7(), id, mm.quantity, mm.value, mm.unit, mm.method, mm.uncertainty ?? null],
      );
    }
    return id;
  }

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-suit-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    const pilotFile = join(dir, 'pilot.json');
    await writeFile(pilotFile, JSON.stringify({ places: [{
      key: REAL.key, name: 'Suitability Test Building', category: 'education', location: { lat: REAL.lat, lon: REAL.lon },
      floors: [{ levelIndex: 0, label: 'Ground' }],
      checkpoints: [
        { key: 'E1', type: 'entrance', name: 'Main door', isPrimaryEntrance: true, levelIndex: 0 },
        { key: 'C1', type: 'corridor', name: 'Corridor', levelIndex: 0 },
      ],
    }] }));
    await seedDatabase(pool, { appEnv: 'test', pilotFile });
    await pool.query(`INSERT INTO users (id, kind, role) VALUES ($1, 'guest', 'contributor')`, [uuidv7()]);

    app = await createApp(loadConfig({ ...env(), APP_ENV: 'test' }));
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
    inject = injector(app);
    prodApp = await createApp(loadConfig({ ...env(), APP_ENV: 'production', AI_PROVIDER: 'gemini', GEMINI_API_KEY: 'dummy-not-used', GEMINI_BASE_URL: 'http://127.0.0.1:9' }));
    await prodApp.init();
    await prodApp.getHttpAdapter().getInstance().ready();
    injectProd = injector(prodApp);
    const g = async (i: ReturnType<typeof injector>) => expectContract(GuestSession, (await i({ method: 'POST', url: '/v1/auth/guest' })).json()).accessToken;
    token = await g(inject);
    prodToken = await g(injectProd);
  });

  afterAll(async () => {
    await app?.close();
    await prodApp?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  it('contract enums equal the engine enums', () => {
    expect([...REQUIREMENT_IDS]).toEqual([...engine.REQUIREMENT_IDS]);
    expect([...SUITABILITY_STATUSES]).toEqual([...engine.SUITABILITY_STATUSES]);
    expect([...REASON_CODES].sort()).toEqual([...engine.REASON_CODES].sort());
  });

  it('GET /v1/catalog returns catalog v1 with 14 requirements, 8 templates and labelled references', async () => {
    const res = await get('/v1/catalog');
    expect(res.statusCode).toBe(200);
    expect(res.headers['cache-control']).toBe('private, max-age=3600');
    const c = expectContract(Catalog, res.json());
    expect(c.catalogVersion).toBe('2026.11-1');
    expect(c.requirements.map((r) => r.id)).toEqual([...REQUIREMENT_IDS]);
    expect(c.templates.map((t) => t.key)).toEqual(['manual_wheelchair', 'powered_wheelchair', 'walker_rollator', 'cane', 'crutches', 'limited_stamina_balance', 'stroller', 'custom']);
    expect(c.templates.every((t) => t.parameters.aidClearWidthCm === null)).toBe(true);
    expect(c.referenceValues.find((v) => v.key === 'ramp_slope_ada_2010')).toMatchObject({ value: 8.33, ratio: '1:12', jurisdiction: 'US' });
    expect((await inject({ method: 'GET', url: '/v1/catalog' })).statusCode).toBe(401);
  });

  describe('FX-01 (labelled demo fixture): same place, different people (08 §12.2)', () => {
    it.each([
      ['A manual wheelchair, 80 cm', template('manual_wheelchair', { parameters: { aidClearWidthCm: 80 } }), 'CANNOT_CONFIRM'],
      ['B ramp important, 75 cm', template('manual_wheelchair', { settings: { R03: 'important' }, parameters: { aidClearWidthCm: 75 } }), 'MEETS_MUST_HAVES'],
      ['C walker', template('walker_rollator'), 'MEETS_MUST_HAVES'],
      ['D cane, both handrails', template('cane', { settings: { R02: 'critical' }, parameters: { handrailSides: 'both' } }), 'MEETS_MUST_HAVES'],
      ['E powered, 85 cm, 5 %', template('powered_wheelchair', { settings: { R03: 'critical' }, parameters: { aidClearWidthCm: 85, maxRampSlopePercent: 5 } }), 'CANNOT_CONFIRM'],
    ])('%s → %s', async (_label, profile, status) => {
      const { results, notFound } = await evaluate([FX_ID], profile);
      expect(notFound).toEqual([]);
      expect(results).toHaveLength(1);
      const r = results[0]!;
      expect(r.status).toBe(status);
      expect(r.isFixture).toBe(true);
      expect(r.chosenEntrance).toEqual({ checkpointId: fxCp('E2'), name: 'E2 Side entrance (east)' });
      expect(r.asOf).toBe('2026-11-27T12:00:00.000Z');
    });

    it('case A reasons match the engine output exactly', async () => {
      const profile = template('manual_wheelchair', { parameters: { aidClearWidthCm: 80 } });
      const { results } = await evaluate([FX_ID], profile);
      const r = results[0]!;
      expect(r.coverage).toEqual({ known: 9, applicable: 11, weighted: 0.8077 });
      expect(r.results[0]).toMatchObject({ requirementId: 'R03', importance: 'critical', state: 'unknown', reason: 'NO_MEASUREMENT', checkpointId: fxCp('E2') });
      expect(r.results.find((x) => x.requirementId === 'R08')).toMatchObject({ state: 'not_satisfied', reason: 'WIDTH_BELOW_MINIMUM', checkpointId: fxCp('RR1'), message: { key: 'R08.WIDTH_BELOW_MINIMUM' } });
      expect(r.otherEntrances).toEqual([{ checkpointId: fxCp('E1'), name: 'E1 Main entrance (north)', failing: ['R01', 'R13'] }]);
    });

    it('catalog version mismatch → 400 with a pointer; malformed profiles → 400', async () => {
      const bad = { ...template('walker_rollator'), catalogVersion: '2025.01-1' };
      const res = await post('/v1/suitability/evaluate', { placeIds: [FX_ID], profile: bad });
      expect(expectProblem(res, 400, 'validation_failed').errors).toEqual([{ pointer: '/body/profile/catalogVersion', message: expect.stringContaining('2026.11-1') }]);
      const extra = await post('/v1/suitability/evaluate', { placeIds: [FX_ID], profile: { ...template('cane'), diagnosis: 'x' } });
      expectProblem(extra, 400, 'validation_failed');
      const zeroWidth = await post('/v1/suitability/evaluate', { placeIds: [FX_ID], profile: template('cane', { parameters: { aidClearWidthCm: 0 } }) });
      expectProblem(zeroWidth, 400, 'validation_failed');
      const tooMany = await post('/v1/suitability/evaluate', { placeIds: Array.from({ length: 51 }, () => uuidv7()), profile: template('cane') });
      expectProblem(tooMany, 400, 'validation_failed');
    });

    it('in production the fixture is not found (and never evaluated)', async () => {
      const res = await post('/v1/suitability/evaluate', { placeIds: [FX_ID], profile: template('cane') }, injectProd, prodToken);
      expect(res.statusCode).toBe(200);
      expect(expectContract(EvaluateSuitabilityResponse, res.json())).toEqual({ results: [], notFound: [FX_ID] });
    });

    it('place detail shows general facts with tiers and dates, labelled as fixture-sourced', async () => {
      const res = await get(`/v1/places/${FX_ID}`);
      const d = expectContract(PlaceDetail, res.json());
      expect(d.isFixture).toBe(true);
      expect(d.sources).toEqual({ communityObservations: 13, venueDeclaredObservations: 0, fromFixture: true });
      expect(d.evidence).toEqual({ publishedObservations: 13, checkpointsWithEvidence: 6, lastObservedAt: '2026-11-22T10:00:00.000Z' });
      expect(d.facts!.find((f) => f.checkpointId === fxCp('E1') && f.key === 'steps.count')).toMatchObject({ value: 4, unit: 'count', tier: 2, state: 'known' });
      expect(d.facts!.find((f) => f.checkpointId === fxCp('RR1') && f.key === 'door.clear_width_cm')).toMatchObject({ value: 78, uncertainty: 1, unit: 'cm' });
      // No personal result in the cacheable detail (07 §4.3).
      expect(JSON.stringify(d)).not.toMatch(/MEETS_|CANNOT_CONFIRM|BARRIER/);
    });
  });

  describe('a place with observations in the database', () => {
    it('no published observations → NO_DATA, empty facts, zero evidence', async () => {
      await publish(realCp('E1'), 'stairs', { visibleStepCount: 3 }, { review: 'suggested', visibility: 'private', origin: 'ai_suggested' });
      const { results } = await evaluate([REAL_ID], template('manual_wheelchair', { parameters: { aidClearWidthCm: 80 } }));
      expect(results[0]!.status).toBe('NO_DATA');
      expect(results[0]!.isFixture).toBe(false);
      const d = expectContract(PlaceDetail, (await get(`/v1/places/${REAL_ID}`)).json());
      expect(d.facts).toEqual([]);
      expect(d.sources).toEqual({ communityObservations: 0, venueDeclaredObservations: 0, fromFixture: false });
    });

    it('published observations + measurements drive the result; switching profiles changes it', async () => {
      await publish(realCp('E1'), 'entrance', { stepFreeRoute: 'no' });
      await publish(realCp('E1'), 'stairs', { visibleStepCount: 2, handrailLeft: 'present', handrailRight: 'present' });
      await publish(realCp('E1'), 'door', { doorOperation: 'manual_swing' }, { measurements: [{ quantity: 'clear_width', value: 900, unit: 'mm', method: 'laser_measure', uncertainty: 5 }] });
      await publish(realCp('C1'), 'surface', { condition: 'firm_even' });
      await publish(null, 'place_survey', { levelCount: 1 });

      const wheelchair = (await evaluate([REAL_ID], template('manual_wheelchair', { parameters: { aidClearWidthCm: 80 } }))).results[0]!;
      expect(wheelchair.status).toBe('BARRIER');
      expect(wheelchair.results.find((x) => x.requirementId === 'R01')).toMatchObject({ state: 'not_satisfied', reason: 'STEPS_EXCEED_LIMIT', checkpointId: realCp('E1') });
      expect(wheelchair.results.find((x) => x.requirementId === 'R04')).toMatchObject({ state: 'satisfied', facts: [{ key: 'door.clear_width_cm', value: 90, tier: 2 }] });
      expect(wheelchair.results.find((x) => x.requirementId === 'R06')).toMatchObject({ state: 'not_applicable', reason: 'SINGLE_LEVEL' });

      const cane = (await evaluate([REAL_ID], template('cane'))).results[0]!;
      expect(cane.status).toBe('NO_MUST_HAVES_SET');
      const caneBoth = (await evaluate([REAL_ID], template('cane', { settings: { R02: 'critical' }, parameters: { handrailSides: 'both' } }))).results[0]!;
      expect(caneBoth.status).toBe('MEETS_MUST_HAVES');
      expect(caneBoth.results.find((x) => x.requirementId === 'R02')).toMatchObject({ state: 'satisfied', reason: 'HANDRAIL_OK' });
      const crutches = (await evaluate([REAL_ID], template('crutches', { parameters: { maxSteps: 2 } }))).results[0]!;
      expect(crutches.results.find((x) => x.requirementId === 'R01')).toMatchObject({ state: 'satisfied', reason: 'STEPS_WITHIN_LIMIT' });
    });

    it('POST /v1/places/query returns both places with a personal summary', async () => {
      const res = await post('/v1/places/query', {
        area: { bbox: { minLon: 20, minLat: 10, maxLon: 30, maxLat: 45 } },
        profile: template('manual_wheelchair', { parameters: { aidClearWidthCm: 80 } }),
        asOf: ASOF,
      });
      expect(res.statusCode, res.body).toBe(200);
      const body = expectContract(QueryPlacesResponse, res.json());
      const byId = new Map(body.items.map((i) => [i.id, i]));
      expect(byId.get(FX_ID)).toMatchObject({ isFixture: true, suitability: { status: 'CANNOT_CONFIRM', coverage: { known: 9, applicable: 11 }, lead: { requirementId: 'R03', state: 'unknown', reason: 'NO_MEASUREMENT' } } });
      expect(byId.get(REAL_ID)).toMatchObject({ isFixture: false, suitability: { status: 'BARRIER', lead: { requirementId: 'R01' } } });
      const bad = await post('/v1/places/query', { area: { bbox: { minLon: 30, minLat: 10, maxLon: 20, maxLat: 45 } }, profile: template('cane') });
      expectProblem(bad, 400, 'validation_failed');
    });

    it('GET /v1/places lists real evidence counts', async () => {
      const res = await get('/v1/places?bbox=20,10,30,45');
      const list = expectContract(PlaceList, res.json());
      expect(list.items.find((i) => i.id === REAL_ID)!.evidence.publishedObservations).toBe(5);
    });
  });

  describe('hasTour (Phase 04 tours table)', () => {
    let version = 0;
    const tour = (placeId: string, status: string, isFixture: boolean) =>
      pool.query(
        `INSERT INTO tours (id, place_id, kind, title, status, version, capture_permission, is_fixture, published_at)
         VALUES ($1, $2, 'photo_walkthrough', '{"en":"Walkthrough","tr":"Gezinti"}', $3, $5, 'test permission', $4, CASE WHEN $3 = 'published' THEN now() END)`,
        [uuidv7(), placeId, status, isFixture, ++version],
      );

    it('is true only with a published tour; fixture tours are hidden in production', async () => {
      await tour(REAL_ID, 'draft', false);
      const before = expectContract(PlaceDetail, (await get(`/v1/places/${REAL_ID}`)).json());
      expect(before.hasTour).toBe(false);
      await tour(REAL_ID, 'published', false);
      await tour(FX_ID, 'published', true);
      expect(expectContract(PlaceDetail, (await get(`/v1/places/${REAL_ID}`)).json()).hasTour).toBe(true);
      const list = expectContract(PlaceList, (await get('/v1/places?bbox=20,10,30,45')).json());
      expect(list.items.find((i) => i.id === REAL_ID)!.hasTour).toBe(true);
      expect(list.items.find((i) => i.id === FX_ID)!.hasTour).toBe(true);
      const prod = expectContract(PlaceDetail, (await get(`/v1/places/${REAL_ID}`, injectProd, prodToken)).json());
      expect(prod.hasTour).toBe(true);
      const prodList = expectContract(PlaceList, (await get('/v1/places?bbox=20,10,30,45', injectProd, prodToken)).json());
      expect(prodList.items.map((i) => i.id)).not.toContain(FX_ID);
    });
  });

  describe('reviews (P1): visitor experience, apart from facts', () => {
    const put = (placeId: string, payload: unknown, t = token) => inject({ method: 'PUT', url: `/v1/places/${placeId}/reviews/me`, payload: payload as object, headers: auth(t) });

    it('one review per user and place; listing has a summary and cursor paging; results do not change', async () => {
      const before = (await evaluate([REAL_ID], template('walker_rollator'))).results[0]!;
      const first = expectContract(Review, (await put(REAL_ID, { answers: { stepFreeEntry: 'no' }, body: 'Two steps, no ramp.', language: 'en', visitDate: '2026-11-20' })).json());
      expect(first).toMatchObject({ isMine: true, authorHandle: null, answers: { stepFreeEntry: 'no', passageQuality: null, restroomUsable: 'not_checked' }, visitDate: '2026-11-20' });
      const again = expectContract(Review, (await put(REAL_ID, { answers: { stepFreeEntry: 'partly', overall: 3 } })).json());
      expect(again.id).toBe(first.id);
      expect(again.body).toBeNull();
      const others = await Promise.all([1, 2].map(async () => expectContract(GuestSession, (await inject({ method: 'POST', url: '/v1/auth/guest' })).json()).accessToken));
      for (const t of others) expect((await put(REAL_ID, { answers: { stepFreeEntry: 'yes', restSpots: 'yes' } }, t)).statusCode).toBe(200);

      const page1 = expectContract(ReviewList, (await get(`/v1/places/${REAL_ID}/reviews?limit=2`)).json());
      expect(page1.summary).toEqual({ count: 3, stepFreeEntry: { yes: 2, no: 0, partly: 1 }, restroomUsable: { yes: 0, no: 0, not_applicable: 0 }, restSpots: { yes: 2, no: 0 } });
      expect(page1.items).toHaveLength(2);
      expect(page1.nextCursor).not.toBeNull();
      const page2 = expectContract(ReviewList, (await get(`/v1/places/${REAL_ID}/reviews?limit=2&cursor=${page1.nextCursor}`)).json());
      expect(page2.items).toHaveLength(1);
      expect(page2.nextCursor).toBeNull();
      expect(page2.items[0]!.isMine).toBe(true);
      expect(new Set([...page1.items, ...page2.items].map((r) => r.id)).size).toBe(3);

      // Reviews never feed the engine.
      expect((await evaluate([REAL_ID], template('walker_rollator'))).results[0]).toEqual(before);
    });

    it('rejects bad input and unknown places', async () => {
      expectProblem(await put(REAL_ID, { answers: { stepFreeEntry: 'maybe' } }), 400, 'validation_failed');
      expectProblem(await put(REAL_ID, { answers: {}, body: 'x'.repeat(2001) }), 400, 'validation_failed');
      expectProblem(await put(uuidv7(), { answers: {} }), 404, 'not_found');
      expectProblem(await get(`/v1/places/${REAL_ID}/reviews?cursor=bad`), 400, 'validation_failed');
      expectProblem(await get(`/v1/places/${FX_ID}/reviews`, injectProd, prodToken), 404, 'not_found');
    });
  });

  describe('search', () => {
    it('finds places by name, tolerates typos and LIKE wildcards', async () => {
      const hit = expectContract(PlaceList, (await get('/v1/places/search?q=fixture%20hall')).json());
      expect(hit.items.map((i) => i.id)).toContain(FX_ID);
      const typo = expectContract(PlaceList, (await get('/v1/places/search?q=Suitabilty%20Test')).json());
      expect(typo.items.map((i) => i.id)).toContain(REAL_ID);
      const wildcard = expectContract(PlaceList, (await get('/v1/places/search?q=%25')).json());
      expect(wildcard.items).toEqual([]);
      const near = expectContract(PlaceList, (await get('/v1/places/search?q=building&near=12.5,22.5&limit=5')).json());
      expect(near.items[0]?.id).toBe(REAL_ID);
      expectProblem(await get('/v1/places/search?q='), 400, 'validation_failed');
      expectProblem(await get('/v1/places/search?q=a&near=200,1'), 400, 'validation_failed');
    });
  });
});
