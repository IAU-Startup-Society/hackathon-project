/**
 * Phase 02 schema (migration 0004_p02_lens): tables exist, enum CHECK lists equal the contract
 * registries, and the 06 §5 trust constraints hold at the database level.
 * Drops and recreates the public schema of the TEST database (same guard as db.test.ts).
 */
import {
  ANALYSIS_PROVIDERS,
  ANALYSIS_STATUSES,
  DEVICE_TIERS,
  FEATURE_TYPES,
  FEATURE_VISIBILITIES,
  FRAME_ORIENTATIONS,
  LIMITATIONS,
  MEDIA_KINDS,
  MEDIA_MIME_TYPES,
  MEDIA_STATUSES,
  MEDIA_VISIBILITIES,
  OBSERVATION_ORIGINS,
  PLACEMENT_METHODS,
  PUBLICATION_STATES,
  REDACTION_STATUSES,
  REVIEW_STATES,
  SCAN_STATUSES,
  SCENE_QUALITIES,
  SCENE_TYPES,
  SPATIAL_FRAME_KINDS,
  TEMPORAL_CLASSES,
  TRACKING_STATES,
  VERIFICATION_LEVELS,
} from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { uuidv7 } from '../../src/common/ids.js';
import { createPool, runMigrations } from '../../src/db/database.js';

const url = process.env.TEST_DATABASE_URL;

describe.skipIf(!url)('lens schema (integration)', () => {
  let pool: pg.Pool;
  let userId: string;
  let placeId: string;

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) {
      throw new Error('TEST_DATABASE_URL must point at an accesslens_test database');
    }
    pool = createPool(url!);
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    userId = uuidv7();
    placeId = uuidv7();
    await pool.query(`INSERT INTO users (id, kind, role) VALUES ($1, 'guest', 'contributor')`, [userId]);
    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source)
       VALUES ($1, 'Test place', 'education', ST_SetSRID(ST_MakePoint(29, 41), 4326)::geography, 'map_pin')`,
      [placeId],
    );
  });

  afterAll(async () => {
    await pool?.end();
  });

  it('creates the six Phase 02 tables', async () => {
    const { rows } = await pool.query<{ table_name: string }>(
      `SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'`,
    );
    expect(rows.map((r) => r.table_name)).toEqual(
      expect.arrayContaining(['scans', 'media_assets', 'scan_frames', 'ai_analyses', 'observations', 'spatial_anchors']),
    );
  });

  it.each([
    ['scans', 'scans_device_tier_check', DEVICE_TIERS],
    ['scans', 'scans_status_check', SCAN_STATUSES],
    ['media_assets', 'media_assets_kind_check', MEDIA_KINDS],
    ['media_assets', 'media_assets_mime_type_check', MEDIA_MIME_TYPES],
    ['media_assets', 'media_assets_status_check', MEDIA_STATUSES],
    ['media_assets', 'media_assets_visibility_check', MEDIA_VISIBILITIES],
    ['media_assets', 'media_assets_redaction_status_check', REDACTION_STATUSES],
    ['scan_frames', 'scan_frames_orientation_check', FRAME_ORIENTATIONS],
    ['scan_frames', 'scan_frames_tracking_state_check', TRACKING_STATES],
    ['ai_analyses', 'ai_analyses_provider_check', ANALYSIS_PROVIDERS],
    ['ai_analyses', 'ai_analyses_status_check', ANALYSIS_STATUSES],
    ['ai_analyses', 'ai_analyses_scene_type_check', SCENE_TYPES],
    ['ai_analyses', 'ai_analyses_scene_quality_check', SCENE_QUALITIES],
    ['observations', 'observations_feature_type_check', FEATURE_TYPES],
    ['observations', 'observations_origin_check', OBSERVATION_ORIGINS],
    ['observations', 'observations_review_state_check', REVIEW_STATES],
    ['observations', 'observations_visibility_check', PUBLICATION_STATES],
    ['observations', 'observations_verification_level_check', VERIFICATION_LEVELS],
    ['observations', 'observations_temporal_class_check', TEMPORAL_CLASSES],
    ['spatial_anchors', 'spatial_anchors_frame_kind_check', SPATIAL_FRAME_KINDS],
    ['spatial_anchors', 'spatial_anchors_placement_method_check', PLACEMENT_METHODS],
    ['observations', 'observations_ai_visibility_check', FEATURE_VISIBILITIES],
    ['observations', 'observations_ai_limitations_check', LIMITATIONS],
  ] as const)('%s.%s equals the contract registry', async (table, name, values) => {
    const { rows } = await pool.query<{ def: string }>(
      `SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint WHERE conrelid = $1::regclass AND conname = $2`,
      [table, name],
    );
    expect(rows).toHaveLength(1);
    const listed = [...rows[0]!.def.matchAll(/'([^']+)'::text/g)].map((m) => m[1]);
    expect(listed).toEqual([...values]);
  });

  const insertObservation = (over: Record<string, unknown>) => {
    const row = {
      id: uuidv7(),
      place_id: placeId,
      feature_type: 'stairs',
      attributes_schema_version: '1.0',
      origin: 'ai_suggested',
      review_state: 'suggested',
      visibility: 'private',
      temporal_class: 'structural',
      observed_at: new Date(),
      created_by: userId,
      confirmed_by: null as string | null,
      published_at: null as Date | null,
      ...over,
    };
    const cols = Object.keys(row);
    return pool.query(
      `INSERT INTO observations (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')})`,
      Object.values(row),
    );
  };

  it('keeps unreviewed AI suggestions private (ai_suggestions_stay_private)', async () => {
    await expect(
      insertObservation({ visibility: 'published', confirmed_by: userId, published_at: new Date() }),
    ).rejects.toThrow(/ai_suggestions_stay_private/);
    await expect(insertObservation({ visibility: 'hidden' })).rejects.toThrow(/ai_suggestions_stay_private/);
    await expect(insertObservation({})).resolves.toBeDefined();
  });

  it('never publishes rejected observations (rejected_not_published)', async () => {
    await expect(
      insertObservation({ review_state: 'rejected', visibility: 'published', confirmed_by: userId, published_at: new Date() }),
    ).rejects.toThrow(/rejected_not_published/);
  });

  it('requires place, confirmer and publish time for published rows', async () => {
    await expect(
      insertObservation({ review_state: 'confirmed', visibility: 'published', published_at: new Date() }),
    ).rejects.toThrow(/published_needs_place_and_confirmer/);
    await expect(
      insertObservation({
        review_state: 'confirmed',
        visibility: 'published',
        place_id: null,
        confirmed_by: userId,
        published_at: new Date(),
      }),
    ).rejects.toThrow(/published_needs_place_and_confirmer/);
    await expect(
      insertObservation({ review_state: 'confirmed', visibility: 'published', confirmed_by: userId, published_at: new Date() }),
    ).resolves.toBeDefined();
  });

  it('refuses public media that is not processed, stripped and redaction-checked (public_media_is_clean)', async () => {
    const insert = (over: Record<string, unknown>) => {
      const row = {
        id: uuidv7(),
        owner_id: userId,
        kind: 'keyframe',
        storage_key: `test/${uuidv7()}.jpg`,
        mime_type: 'image/jpeg',
        byte_size: 1000,
        status: 'ready',
        visibility: 'public',
        metadata_stripped: true,
        redaction_status: 'reviewed',
        ...over,
      };
      const cols = Object.keys(row);
      return pool.query(
        `INSERT INTO media_assets (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')})`,
        Object.values(row),
      );
    };
    await expect(insert({ metadata_stripped: false })).rejects.toThrow(/public_media_is_clean/);
    await expect(insert({ redaction_status: 'pending' })).rejects.toThrow(/public_media_is_clean/);
    await expect(insert({ status: 'processing' })).rejects.toThrow(/public_media_is_clean/);
    await expect(insert({})).resolves.toBeDefined();
    await expect(insert({ visibility: 'private', metadata_stripped: false, redaction_status: 'pending' })).resolves.toBeDefined();
  });

  it('accepts only known limitation codes in ai_limitations (migration 0006)', async () => {
    await expect(insertObservation({ ai_limitations: ['occluded', 'far_away'], ai_visibility: 'uncertain' })).resolves.toBeDefined();
    await expect(insertObservation({ ai_limitations: ['made_up'] })).rejects.toThrow(/observations_ai_limitations_check/);
  });

  it('rejects fixture analyses from a non-fixture provider and malformed pose arrays', async () => {
    const scanId = uuidv7();
    const mediaId = uuidv7();
    const frameId = uuidv7();
    await pool.query(
      `INSERT INTO scans (id, owner_id, device_tier, app_version, retention_until) VALUES ($1, $2, 'ar', '1.0', now() + interval '7 days')`,
      [scanId, userId],
    );
    await pool.query(
      `INSERT INTO media_assets (id, owner_id, kind, storage_key, mime_type, byte_size) VALUES ($1, $2, 'keyframe', $3, 'image/jpeg', 10)`,
      [mediaId, userId, `k/${mediaId}`],
    );
    await expect(
      pool.query(
        `INSERT INTO scan_frames (id, scan_id, media_asset_id, client_frame_id, captured_at, image_width, image_height, orientation, camera_intrinsics)
         VALUES ($1, $2, $3, $4, now(), 10, 10, 'right', ARRAY[1,2,3]::real[])`,
        [uuidv7(), scanId, mediaId, uuidv7()],
      ),
    ).rejects.toThrow(/scan_frames_camera_intrinsics_check/);
    await pool.query(
      `INSERT INTO scan_frames (id, scan_id, media_asset_id, client_frame_id, captured_at, image_width, image_height, orientation)
       VALUES ($1, $2, $3, $4, now(), 10, 10, 'right')`,
      [frameId, scanId, mediaId, uuidv7()],
    );
    await expect(
      pool.query(
        `INSERT INTO ai_analyses (id, scan_frame_id, provider, model, prompt_version, schema_version, status, is_fixture)
         VALUES ($1, $2, 'gemini', 'm', 'p', '1.0', 'succeeded', true)`,
        [uuidv7(), frameId],
      ),
    ).rejects.toThrow(/ai_analyses_fixture_provider_check/);
  });
});
