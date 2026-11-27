/**
 * MediaService against the real test database and a temporary local storage root:
 * stored objects are re-encoded and metadata-free, rows are private and ready, limits map to
 * problem codes. Drops and recreates the public schema of the TEST database.
 */
import { mkdtemp, readdir, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import pg from 'pg';
import sharp from 'sharp';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { uuidv7 } from '../../src/common/ids.js';
import { ProblemException } from '../../src/common/problem/problem.js';
import { createDb, createPool, runMigrations } from '../../src/db/database.js';
import { MediaService } from '../../src/media/media.service.js';
import { LocalStorageAdapter } from '../../src/storage/local-storage.adapter.js';
import { jpegWithMetadata } from '../media-fixtures.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('media pipeline (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let media: MediaService;
  let storage: LocalStorageAdapter;
  let ownerId: string;
  let otherId: string;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must be a test database');
    pool = createPool(url!);
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-media-'));
    storage = new LocalStorageAdapter(dir);
    media = new MediaService(createDb(pool), storage);
    ownerId = uuidv7();
    otherId = uuidv7();
    await pool.query(`INSERT INTO users (id, kind) VALUES ($1, 'guest'), ($2, 'guest')`, [ownerId, otherId]);
  });

  afterAll(async () => {
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  it('stores a re-encoded, metadata-free private keyframe with an opaque key', async () => {
    const input = await jpegWithMetadata(320, 240);
    const { asset, jpeg } = await media.storeImage({
      ownerId,
      kind: 'keyframe',
      bytes: input,
      expectSize: { width: 320, height: 240 },
    });
    expect(asset).toMatchObject({
      ownerId,
      kind: 'keyframe',
      mimeType: 'image/jpeg',
      status: 'ready',
      visibility: 'private',
      metadataStripped: true,
      redactionStatus: 'pending',
      width: 320,
      height: 240,
      byteSize: jpeg.length,
    });
    expect(asset.storageKey).toMatch(/^media\/keyframe\/[0-9a-f]{32}\.jpg$/);
    const stored = await storage.get(asset.storageKey);
    expect(stored?.equals(jpeg)).toBe(true);
    const meta = await sharp(stored!).metadata();
    expect(meta.exif).toBeUndefined();
    expect(stored!.includes(Buffer.from('SecretCam'))).toBe(false);

    expect(await media.findOwned(asset.id, ownerId)).not.toBeNull();
    expect(await media.findOwned(asset.id, otherId)).toBeNull();
  });

  it('maps limits to problem codes and stores nothing on rejection', async () => {
    const before = await pool.query('SELECT count(*)::int AS n FROM media_assets');
    const code = (p: Promise<unknown>) =>
      p.then(
        () => null,
        (e: unknown) => (e instanceof ProblemException ? e.code : 'other'),
      );
    expect(await code(media.storeImage({ ownerId, kind: 'keyframe', bytes: Buffer.alloc(1_500_001, 0xff) }))).toBe(
      'payload_too_large',
    );
    expect(await code(media.storeImage({ ownerId, kind: 'keyframe', bytes: Buffer.from('GIF89a…') }))).toBe(
      'unsupported_media_type',
    );
    expect(
      await code(
        media.storeImage({ ownerId, kind: 'keyframe', bytes: await jpegWithMetadata(100, 50), expectSize: { width: 50, height: 100 } }),
      ),
    ).toBe('validation_failed');
    const after = await pool.query('SELECT count(*)::int AS n FROM media_assets');
    expect(after.rows[0].n).toBe(before.rows[0].n);
  });

  it('delete removes the object and marks the row deleted', async () => {
    const { asset } = await media.storeImage({ ownerId, kind: 'photo', bytes: await jpegWithMetadata(50, 50) });
    await media.delete(asset);
    expect(await storage.get(asset.storageKey)).toBeNull();
    expect(await media.findOwned(asset.id, ownerId)).toBeNull();
    const files = await readdir(join(dir, 'media', 'photo'));
    expect(files).toHaveLength(0);
  });
});
