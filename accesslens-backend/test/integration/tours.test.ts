/**
 * Phase 04 presigned uploads (07 §4.8) and tours (07 §4.9) against the real test database.
 * Every response is validated with the contract schemas (expectContract: parses AND no extra fields).
 * All places, observations and images here are synthetic test data.
 */
import { createHash } from 'node:crypto';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import {
  type GuestSession,
  TourDetail,
  TourItemCreated,
  TourList,
  UploadCompleted,
  UploadCreated,
} from '@accesslens/contracts';
import pg from 'pg';
import sharp from 'sharp';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;
const L = (en: string, tr: string) => ({ en, tr });

/** A JPEG that carries EXIF including GPS, as an iPhone photo would. */
async function photoWithGps(width: number, height: number): Promise<Buffer> {
  return sharp({ create: { width, height, channels: 3, background: { r: 120, g: 140, b: 160 } } })
    .withExif({
      IFD0: { Make: 'TestCam', Model: 'Test 1', Copyright: 'synthetic' },
      IFD3: { GPSLatitudeRef: 'N', GPSLatitude: '40/1 59/1 22/1', GPSLongitudeRef: 'E', GPSLongitude: '28/1 47/1 48/1' },
    })
    .jpeg({ quality: 80 })
    .toBuffer();
}
const sha = (b: Buffer) => createHash('sha256').update(b).digest('hex');

describe.skipIf(!url)('uploads and tours API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let author: GuestSession;
  let other: GuestSession;
  let viewer: GuestSession;
  const placeId = uuidv7();
  const otherPlaceId = uuidv7();
  const cp = { entrance: uuidv7(), corridor: uuidv7(), restroom: uuidv7() };
  const obs = { published: uuidv7(), draft: uuidv7(), otherPlace: uuidv7() };
  const bearer = (s: GuestSession) => ({ authorization: `Bearer ${s.accessToken}` });

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-tours-'));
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
    const guest = async () => (await inject({ method: 'POST', url: '/v1/auth/guest' })).json() as GuestSession;
    author = await guest();
    other = await guest();
    viewer = await guest();
    await pool.query(`UPDATE users SET role = 'contributor' WHERE id = ANY($1::uuid[])`, [[author.user.id, other.user.id]]);

    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source) VALUES
       ($1, 'Tour Test Hall', 'education', ST_SetSRID(ST_MakePoint(20.5, 10.5), 4326)::geography, 'map_pin'),
       ($2, 'Other Hall', 'education', ST_SetSRID(ST_MakePoint(20.7, 10.7), 4326)::geography, 'map_pin')`,
      [placeId, otherPlaceId],
    );
    await pool.query(
      `INSERT INTO checkpoints (id, place_id, type, name) VALUES
       ($1, $4, 'entrance', 'Entrance'), ($2, $4, 'corridor', 'Corridor'), ($3, $4, 'restroom', 'Restroom door')`,
      [cp.entrance, cp.corridor, cp.restroom, placeId],
    );
    const insertObs = (id: string, place: string, published: boolean) =>
      pool.query(
        `INSERT INTO observations (id, place_id, checkpoint_id, feature_type, attributes, attributes_schema_version, origin,
                                   review_state, visibility, verification_level, temporal_class, observed_at, created_by,
                                   confirmed_by, confirmed_at, published_at)
         VALUES ($1, $2, $3, 'stairs', '{"visibleStepCount": 3, "handrailLeft": "present", "unknownKey": 1}', '1.0', 'manual',
                 'confirmed', $4, 'contributor_confirmed', 'structural', now(), $5, $5, now(), $6)`,
        [id, place, place === placeId ? cp.entrance : null, published ? 'published' : 'private', author.user.id, published ? new Date() : null],
      );
    await insertObs(obs.published, placeId, true);
    await insertObs(obs.draft, placeId, false);
    await insertObs(obs.otherPlace, otherPlaceId, true);
  });

  afterAll(async () => {
    await app?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  async function startUpload(session: GuestSession, bytes: Buffer, over: Record<string, unknown> = {}) {
    const res = await inject({
      method: 'POST',
      url: '/v1/media/uploads',
      headers: bearer(session),
      payload: { kind: 'photo', mimeType: 'image/jpeg', byteSize: bytes.length, sha256: sha(bytes), placeId, ...over },
    });
    expect(res.statusCode).toBe(201);
    return expectContract(UploadCreated, res.json());
  }
  const put = (slot: UploadCreated, bytes: Buffer, contentType = 'image/jpeg') =>
    inject({ method: 'PUT', url: slot.upload.url, headers: { 'content-type': contentType }, payload: bytes });
  const complete = (session: GuestSession, mediaId: string) =>
    inject({ method: 'POST', url: `/v1/media/${mediaId}/complete`, headers: bearer(session) });

  async function uploadPhoto(session = author, width = 1600, height = 1200): Promise<string> {
    const bytes = await photoWithGps(width, height);
    const slot = await startUpload(session, bytes);
    expect((await put(slot, bytes)).statusCode).toBe(204);
    const done = expectContract(UploadCompleted, (await complete(session, slot.mediaId)).json());
    expect(done.status).toBe('ready');
    return slot.mediaId;
  }

  // ── uploads ────────────────────────────────────────────────────────────────

  describe('presigned uploads', () => {
    it('re-encodes without any metadata and stores display + thumbnail versions', async () => {
      const bytes = await photoWithGps(3000, 2000);
      expect((await sharp(bytes).metadata()).exif).toBeDefined();
      const slot = await startUpload(author, bytes);
      expect(slot.upload).toMatchObject({ method: 'PUT', headers: { 'Content-Type': 'image/jpeg' } });
      expect(slot.upload.url).toMatch(/^\/v1\/media\/uploads\//);
      expect((await put(slot, bytes)).statusCode).toBe(204);
      const done = expectContract(UploadCompleted, (await complete(author, slot.mediaId)).json());
      expect(done).toEqual({ mediaId: slot.mediaId, status: 'ready', width: 2048, height: 1365, rejectionReason: null });

      const { rows } = await pool.query(
        `SELECT status, visibility, metadata_stripped, redaction_status, mime_type, storage_key FROM media_assets WHERE id = $1`,
        [slot.mediaId],
      );
      expect(rows[0]).toMatchObject({ status: 'ready', visibility: 'private', metadata_stripped: true, redaction_status: 'pending' });
      const stored = await import('node:fs/promises').then((fs) => fs.readFile(join(dir, 'storage', rows[0].storage_key)));
      const meta = await sharp(stored).metadata();
      expect(meta.exif).toBeUndefined();
      expect(meta.xmp).toBeUndefined();
      expect(meta.iptc).toBeUndefined();
      expect(stored.includes(Buffer.from('TestCam'))).toBe(false);
      const thumb = await import('node:fs/promises').then((fs) =>
        fs.readFile(join(dir, 'storage', rows[0].storage_key.replace(/\.jpg$/, '-thumb.jpg'))),
      );
      expect((await sharp(thumb).metadata()).width).toBe(512);
      // Completing again is idempotent.
      expect(expectContract(UploadCompleted, (await complete(author, slot.mediaId)).json()).status).toBe('ready');
    });

    it('rejects a body whose size or type differs from the declaration, and bad signatures', async () => {
      const bytes = await photoWithGps(800, 600);
      const slot = await startUpload(author, bytes);
      expectProblem(await put(slot, Buffer.concat([bytes, Buffer.from('x')])), 400, 'validation_failed');
      expectProblem(await put(slot, bytes, 'image/png'), 415, 'unsupported_media_type');
      expectProblem(
        await inject({ method: 'PUT', url: slot.upload.url.replace(/sig=[^&]+/, 'sig=AAAA'), headers: { 'content-type': 'image/jpeg' }, payload: bytes }),
        403,
        'forbidden',
      );
      // Nothing was stored, so completing is a retryable conflict.
      expectProblem(await complete(author, slot.mediaId), 409, 'conflict');
    });

    it('marks a checksum mismatch and a non-2:1 panorama as rejected', async () => {
      const bytes = await photoWithGps(800, 600);
      const wrong = await startUpload(author, bytes, { sha256: 'a'.repeat(64) });
      expect((await put(wrong, bytes)).statusCode).toBe(204);
      expect(expectContract(UploadCompleted, (await complete(author, wrong.mediaId)).json())).toMatchObject({
        status: 'rejected',
        rejectionReason: 'checksum_mismatch',
      });
      const pano = await photoWithGps(1500, 1000);
      const slot = await startUpload(author, pano, { kind: 'panorama_equirect' });
      await put(slot, pano);
      expect(expectContract(UploadCompleted, (await complete(author, slot.mediaId)).json())).toMatchObject({
        status: 'rejected',
        rejectionReason: 'panorama_not_2_to_1',
      });
    });

    it('accepts uploads from contributors only; others cannot complete them; HEIC is refused', async () => {
      const bytes = await photoWithGps(400, 300);
      expectProblem(
        await inject({
          method: 'POST',
          url: '/v1/media/uploads',
          headers: bearer(viewer),
          payload: { kind: 'photo', mimeType: 'image/jpeg', byteSize: bytes.length, sha256: sha(bytes) },
        }),
        403,
        'forbidden',
      );
      expectProblem(
        await inject({
          method: 'POST',
          url: '/v1/media/uploads',
          headers: bearer(author),
          payload: { kind: 'photo', mimeType: 'image/heic', byteSize: 10, sha256: sha(bytes) },
        }),
        400,
        'validation_failed',
      );
      expectProblem(
        await inject({
          method: 'POST',
          url: '/v1/media/uploads',
          headers: bearer(author),
          payload: { kind: 'photo', mimeType: 'image/jpeg', byteSize: 10_000_001, sha256: sha(bytes) },
        }),
        413,
        'payload_too_large',
      );
      const slot = await startUpload(author, bytes);
      await put(slot, bytes);
      expectProblem(await complete(other, slot.mediaId), 404, 'not_found');
    });
  });

  // ── tours ──────────────────────────────────────────────────────────────────

  describe('tours', () => {
    let tourId: string;
    const nodes: string[] = [];

    const post = (path: string, payload: unknown, session = author) =>
      inject({ method: 'POST', url: `/v1/tours${path}`, headers: bearer(session), payload: payload as Record<string, unknown> });
    const created = async (res: Awaited<ReturnType<typeof post>>) => {
      expect(res.statusCode).toBe(201);
      return expectContract(TourItemCreated, res.json()).id;
    };

    it('creates a draft that only its author can see', async () => {
      expectProblem(await post('', { placeId, kind: 'photo_walkthrough', title: L('A', 'B'), capturePermission: 'Test' }, viewer), 403, 'forbidden');
      expectProblem(await post('', { placeId, kind: 'mesh_3d', title: L('A', 'B'), capturePermission: 'Test' }), 400, 'validation_failed');
      expectProblem(await post('', { placeId, kind: 'photo_walkthrough', title: { en: 'Only English' }, capturePermission: 'Test' }), 400, 'validation_failed');
      const res = await post('', {
        placeId,
        kind: 'photo_walkthrough',
        title: L('Test walkthrough', 'Test turu'),
        capturePermission: 'Test permission, 2026-11-27',
      });
      expect(res.statusCode).toBe(201);
      const draft = expectContract(TourDetail, res.json());
      expect(draft).toMatchObject({ status: 'draft', version: 1, startNodeId: null, nodes: [], isFixture: false, placeName: 'Tour Test Hall' });
      tourId = draft.id;
      expectProblem(await inject({ method: 'GET', url: `/v1/tours/${tourId}`, headers: bearer(viewer) }), 404, 'not_found');
      const list = expectContract(TourList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/tours`, headers: bearer(viewer) })).json());
      expect(list.items).toEqual([]);
    });

    it('adds stops, links and hotspots with checks', async () => {
      const m = [await uploadPhoto(), await uploadPhoto(author, 1200, 1600), await uploadPhoto()];
      const stops = [
        { checkpointId: cp.entrance, caption: L('Entrance', 'Giriş') },
        { checkpointId: cp.corridor, caption: L('Corridor', 'Koridor') },
        { checkpointId: cp.restroom, caption: L('Restroom door', 'Tuvalet kapısı') },
      ];
      for (const [i, s] of stops.entries()) {
        nodes.push(await created(await post(`/${tourId}/nodes`, { mediaId: m[i], projection: 'flat', ...s })));
      }
      // Media must be the author's own, ready photo; projection must match the tour kind.
      const foreign = await uploadPhoto(other);
      expectProblem(await post(`/${tourId}/nodes`, { mediaId: foreign, projection: 'flat', caption: L('x', 'y') }), 404, 'not_found');
      expectProblem(await post(`/${tourId}/nodes`, { mediaId: m[0], projection: 'equirectangular', caption: L('x', 'y') }), 400, 'validation_failed');
      expectProblem(await post(`/${tourId}/nodes`, { mediaId: m[0], projection: 'flat', caption: L('x', 'y'), sortIndex: 0 }), 409, 'conflict');

      const link = (from: number, to: number, en: string, tr: string, anchor: unknown = { kind: 'image', x: 0.5, y: 0.6 }) =>
        post(`/${tourId}/links`, { fromNodeId: nodes[from], toNodeId: nodes[to], label: L(en, tr), anchor });
      await created(await link(0, 1, 'To the corridor', 'Koridora'));
      await created(await link(1, 2, 'To the restroom door', 'Tuvalet kapısına'));
      await created(await link(1, 0, 'Back to the entrance', 'Girişe dön'));
      await created(await link(2, 1, 'Back to the corridor', 'Koridora dön'));
      expectProblem(await link(0, 1, 'Again', 'Tekrar'), 409, 'conflict');
      expectProblem(await link(0, 0, 'Self', 'Kendi'), 400, 'validation_failed');
      expectProblem(await link(0, 2, 'Sphere', 'Küre', { kind: 'spherical', yawDeg: 0, pitchDeg: 0 }), 400, 'validation_failed');

      const hotspot = (node: number, payload: Record<string, unknown>, session = author) =>
        post(`/${tourId}/hotspots`, { nodeId: nodes[node], anchor: { kind: 'image', x: 0.2, y: 0.7 }, ...payload }, session);
      await created(await hotspot(0, { kind: 'observation', observationId: obs.published, anchor: { kind: 'image', x: 0.8, y: 0.71 } }));
      await created(await hotspot(0, { kind: 'info', label: L('Info desk', 'Danışma'), anchor: { kind: 'image', x: 0.3, y: 0.2 } }));
      await created(await hotspot(0, { kind: 'observation', observationId: obs.draft, anchor: { kind: 'image', x: 0.1, y: 0.72 } }));
      expectProblem(await hotspot(1, { kind: 'observation', observationId: obs.otherPlace }), 400, 'validation_failed');
      expectProblem(await hotspot(1, { kind: 'observation' }), 400, 'validation_failed');
      expectProblem(await hotspot(1, { kind: 'info' }), 400, 'validation_failed');
      expectProblem(await hotspot(1, { kind: 'observation', observationId: uuidv7() }), 404, 'not_found');
      // Another contributor cannot edit the draft (and cannot even see it).
      expectProblem(await hotspot(1, { kind: 'info', label: L('x', 'y') }, other), 404, 'not_found');
    });

    it('refuses to publish while a hotspot points to an unpublished observation or restroom images are unreviewed', async () => {
      const attestation = { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true };
      expectProblem(await post(`/${tourId}/publish`, { attestation: { ...attestation, noIdentifiablePeople: false } }), 400, 'validation_failed');
      const problem = expectProblem(await post(`/${tourId}/publish`, { attestation }), 409, 'conflict');
      expect(problem.errors?.map((e) => e.message).sort()).toEqual(['hotspot_observation_not_published', 'restroom_images_not_reviewed']);
      const { rows } = await pool.query(`SELECT status FROM tours WHERE id = $1`, [tourId]);
      expect(rows[0].status).toBe('draft');

      // The contributor publishes the observation (Phase 02's flow; simulated here) and reviews the restroom images.
      await pool.query(`UPDATE observations SET visibility = 'published', published_at = now() WHERE id = $1`, [obs.draft]);
      const res = await post(`/${tourId}/publish`, { attestation, restroomImagesReviewed: true });
      expect(res.statusCode).toBe(200);
      const tour = expectContract(TourDetail, res.json());
      expect(tour.status).toBe('published');
      expect(tour.startNodeId).toBe(nodes[0]);
      const media = await pool.query(
        `SELECT DISTINCT visibility, redaction_status FROM media_assets WHERE id IN (SELECT media_asset_id FROM tour_nodes WHERE tour_id = $1)`,
        [tourId],
      );
      expect(media.rows).toEqual([{ visibility: 'public', redaction_status: 'reviewed' }]);
    });

    it('serves the published detail to everyone: reading order, summaries, observation cards, signed images', async () => {
      const res = await inject({ method: 'GET', url: `/v1/tours/${tourId}`, headers: bearer(viewer) });
      expect(res.statusCode).toBe(200);
      const tour = expectContract(TourDetail, res.json());
      expect(tour.nodes.map((n) => n.caption.tr)).toEqual(['Giriş', 'Koridor', 'Tuvalet kapısı']);
      const [first, second] = tour.nodes;
      // Top-to-bottom, then left-to-right within a 5 % band: info (y .2), then x .1 and x .8 at y ≈ .7.
      expect(first!.hotspots.map((h) => h.kind)).toEqual(['info', 'observation', 'observation']);
      expect(first!.hotspots[1]!.observation!.id).toBe(obs.draft);
      expect(first!.hotspots[2]!.observation).toMatchObject({
        id: obs.published,
        featureType: 'stairs',
        attributes: { visibleStepCount: 3, handrailLeft: 'present' },
        verificationLevel: 'contributor_confirmed',
        publicationState: 'published',
        checkpointId: cp.entrance,
      });
      expect(first!.summary).toEqual({ stopNumber: 1, stopCount: 3, observationHotspotCount: 2, infoHotspotCount: 1, exitCount: 1 });
      expect(second!.links.map((l) => l.label.en)).toEqual(['Back to the entrance', 'To the restroom door']);
      expect(second!.links[0]).toMatchObject({ checkpointConnectionId: null, connectionMode: null });
      expect(second!.checkpoint).toEqual({ id: cp.corridor, type: 'corridor', name: 'Corridor' });
      expect(second!.media).toMatchObject({ width: 1200, height: 1600 });

      // The signed URL works without a bearer token and returns a metadata-free JPEG; tampering fails.
      const img = await inject({ method: 'GET', url: first!.media.url });
      expect(img.statusCode).toBe(200);
      expect(img.headers['content-type']).toBe('image/jpeg');
      expect((await sharp(img.rawPayload).metadata()).exif).toBeUndefined();
      const thumb = await inject({ method: 'GET', url: first!.media.thumbnailUrl! });
      expect((await sharp(thumb.rawPayload).metadata()).width).toBe(512);
      expectProblem(await inject({ method: 'GET', url: first!.media.url.replace('v=display', 'v=thumb') }), 403, 'forbidden');
      const expired = first!.media.url.replace(/exp=\d+/, 'exp=1000');
      expectProblem(await inject({ method: 'GET', url: expired }), 403, 'forbidden');

      const list = expectContract(TourList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/tours`, headers: bearer(viewer) })).json());
      expect(list.items).toEqual([
        expect.objectContaining({ id: tourId, kind: 'photo_walkthrough', status: 'published', stopCount: 3, version: 1 }),
      ]);
      // Published tours are no longer editable.
      expectProblem(await post(`/${tourId}/nodes`, { mediaId: first!.media.mediaId, projection: 'flat', caption: L('x', 'y') }), 409, 'conflict');
    });

    it('drops a hotspot from the published tour when its observation is hidden later', async () => {
      await pool.query(`UPDATE observations SET visibility = 'hidden', hidden_reason = 'test' WHERE id = $1`, [obs.draft]);
      const tour = expectContract(TourDetail, (await inject({ method: 'GET', url: `/v1/tours/${tourId}`, headers: bearer(viewer) })).json());
      expect(tour.nodes[0]!.hotspots.map((h) => h.observation?.id ?? 'info')).toEqual(['info', obs.published]);
      expect(tour.nodes[0]!.summary.observationHotspotCount).toBe(1);
    });

    it('publishing a new version archives the old one', async () => {
      const v2 = expectContract(
        TourDetail,
        (await post('', { placeId, kind: 'photo_walkthrough', title: L('V2', 'V2'), capturePermission: 'Test permission' })).json(),
      );
      expect(v2.version).toBe(2);
      expectProblem(
        await post(`/${v2.id}/publish`, { attestation: { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true } }),
        409,
        'conflict',
      );
      await created(await post(`/${v2.id}/nodes`, { mediaId: await uploadPhoto(), projection: 'flat', caption: L('Only stop', 'Tek durak') }));
      const published = await post(`/${v2.id}/publish`, {
        attestation: { hadPermissionToCapture: true, noIdentifiablePeople: true, notASensitiveSpace: true },
      });
      expect(published.statusCode).toBe(200);
      const { rows } = await pool.query(`SELECT id, status FROM tours WHERE place_id = $1 ORDER BY version`, [placeId]);
      expect(rows.map((r) => r.status)).toEqual(['archived', 'published']);
      const list = expectContract(TourList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/tours`, headers: bearer(viewer) })).json());
      expect(list.items.map((t) => t.id)).toEqual([v2.id]);
      // The archived version is visible to its author only.
      expectProblem(await inject({ method: 'GET', url: `/v1/tours/${tourId}`, headers: bearer(viewer) }), 404, 'not_found');
      expect((await inject({ method: 'GET', url: `/v1/tours/${tourId}`, headers: bearer(author) })).statusCode).toBe(200);
    });
  });
});
