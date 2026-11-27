/**
 * Phase 04 schema (migration 0005_p04_tours): tables exist, enum CHECK lists equal the contract
 * registries, and the integrity rules (bilingual text, anchor shapes, one published tour per kind,
 * hotspot kinds, connection ends) hold at the database level.
 * Drops and recreates the public schema of the TEST database (same guard as db.test.ts).
 */
import { CONNECTION_MODES, HOTSPOT_KINDS, TOUR_KINDS, TOUR_NODE_PROJECTIONS, TOUR_STATUSES } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { uuidv7 } from '../../src/common/ids.js';
import { createPool, runMigrations } from '../../src/db/database.js';

const url = process.env.TEST_DATABASE_URL;
const L = (en: string, tr: string) => JSON.stringify({ en, tr });

describe.skipIf(!url)('tours schema (integration)', () => {
  let pool: pg.Pool;
  const userId = uuidv7();
  const placeId = uuidv7();
  const cpA = uuidv7();
  const cpB = uuidv7();
  const mediaId = uuidv7();

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) {
      throw new Error('TEST_DATABASE_URL must point at an accesslens_test database');
    }
    pool = createPool(url!);
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    await pool.query(`INSERT INTO users (id, kind, role) VALUES ($1, 'guest', 'contributor')`, [userId]);
    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source)
       VALUES ($1, 'Test place', 'education', ST_SetSRID(ST_MakePoint(29, 41), 4326)::geography, 'map_pin')`,
      [placeId],
    );
    await pool.query(
      `INSERT INTO checkpoints (id, place_id, type, name) VALUES ($1, $3, 'entrance', 'A'), ($2, $3, 'corridor', 'B')`,
      [cpA, cpB, placeId],
    );
    await pool.query(
      `INSERT INTO media_assets (id, owner_id, kind, storage_key, mime_type, byte_size)
       VALUES ($1, $2, 'photo', $3, 'image/jpeg', 100)`,
      [mediaId, userId, `test/${mediaId}`],
    );
  });

  afterAll(async () => {
    await pool?.end();
  });

  it('creates the five Phase 04 tables', async () => {
    const { rows } = await pool.query<{ table_name: string }>(
      `SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'`,
    );
    expect(rows.map((r) => r.table_name)).toEqual(
      expect.arrayContaining(['checkpoint_connections', 'tours', 'tour_nodes', 'tour_links', 'hotspots']),
    );
  });

  it.each([
    ['checkpoint_connections', 'checkpoint_connections_mode_check', CONNECTION_MODES],
    ['tours', 'tours_kind_check', TOUR_KINDS],
    ['tours', 'tours_status_check', TOUR_STATUSES],
    ['tour_nodes', 'tour_nodes_projection_check', TOUR_NODE_PROJECTIONS],
    ['hotspots', 'hotspots_kind_check', HOTSPOT_KINDS],
  ] as const)('%s.%s equals the contract registry', async (table, name, values) => {
    const { rows } = await pool.query<{ def: string }>(
      `SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint WHERE conrelid = $1::regclass AND conname = $2`,
      [table, name],
    );
    expect(rows).toHaveLength(1);
    const listed = [...rows[0]!.def.matchAll(/'([^']+)'::text/g)].map((m) => m[1]);
    expect(listed).toEqual([...values]);
  });

  it('adds the observations.connection_id foreign key left by Phase 02', async () => {
    const { rows } = await pool.query(
      `SELECT 1 FROM pg_constraint WHERE conname = 'observations_connection_id_checkpoint_connections_id_fk'`,
    );
    expect(rows).toHaveLength(1);
  });

  it('rejects a connection from a checkpoint to itself', async () => {
    await expect(
      pool.query(
        `INSERT INTO checkpoint_connections (id, place_id, from_checkpoint_id, to_checkpoint_id, mode)
         VALUES ($1, $2, $3, $3, 'walkway')`,
        [uuidv7(), placeId, cpA],
      ),
    ).rejects.toThrow(/checkpoint_connections_distinct_ends/);
  });

  const insertTour = (over: Record<string, unknown> = {}) => {
    const row = {
      id: uuidv7(),
      place_id: placeId,
      kind: 'photo_walkthrough',
      title: L('Walkthrough', 'Tur'),
      capture_permission: 'Test permission',
      created_by: userId,
      ...over,
    };
    const cols = Object.keys(row);
    return pool
      .query(`INSERT INTO tours (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')})`, Object.values(row))
      .then(() => row.id);
  };

  it('requires both languages in the title', async () => {
    await expect(insertTour({ title: JSON.stringify({ en: 'Only English' }), version: 50 })).rejects.toThrow(/tours_title_check/);
    await expect(insertTour({ title: L('x', ' '), version: 51 })).rejects.toThrow(/tours_title_check/);
    await expect(insertTour({ title: JSON.stringify({ en: 'x', tr: 5 }), version: 54 })).rejects.toThrow(/tours_title_check/);
  });

  it('requires a capture permission and a publication date when published', async () => {
    await expect(insertTour({ capture_permission: ' ', version: 52 })).rejects.toThrow(/tours_capture_permission_check/);
    await expect(insertTour({ status: 'published', version: 53 })).rejects.toThrow(/tours_published_needs_date/);
  });

  it('allows at most one published tour per place and kind', async () => {
    await insertTour({ status: 'published', published_at: new Date(), version: 1 });
    await expect(insertTour({ status: 'published', published_at: new Date(), version: 2 })).rejects.toThrow(
      /tours_one_published_per_kind/,
    );
    await expect(insertTour({ status: 'archived', version: 2 })).resolves.toBeDefined();
  });

  it('validates anchor shapes and hotspot kinds', async () => {
    const tourId = await insertTour({ version: 10 });
    const n1 = uuidv7();
    const n2 = uuidv7();
    await pool.query(
      `INSERT INTO tour_nodes (id, tour_id, media_asset_id, projection, caption, sort_index)
       VALUES ($1, $3, $4, 'flat', $5, 0), ($2, $3, $4, 'flat', $5, 1)`,
      [n1, n2, tourId, mediaId, L('Stop', 'Durak')],
    );
    const link = (anchor: unknown) =>
      pool.query(
        `INSERT INTO tour_links (id, tour_id, from_node_id, to_node_id, anchor, label) VALUES ($1, $2, $3, $4, $5, $6)`,
        [uuidv7(), tourId, n1, n2, JSON.stringify(anchor), L('Next', 'Sonraki')],
      );
    await expect(link({ kind: 'image', x: 1.2, y: 0.5 })).rejects.toThrow(/tour_links_anchor_check/);
    await expect(link({ kind: 'image', x: '0.5', y: 0.5 })).rejects.toThrow(/tour_links_anchor_check/);
    await expect(link({ kind: 'spherical', yawDeg: 200, pitchDeg: 0 })).rejects.toThrow(/tour_links_anchor_check/);
    await expect(link({ kind: 'box' })).rejects.toThrow(/tour_links_anchor_check/);
    await expect(link({})).rejects.toThrow(/tour_links_anchor_check/);
    await expect(link({ kind: 'image', x: 0.5 })).rejects.toThrow(/tour_links_anchor_check/);
    await expect(link({ kind: 'image', x: 0.5, y: 0.5 })).resolves.toBeDefined();
    await expect(link({ kind: 'spherical', yawDeg: 10, pitchDeg: 0 })).rejects.toThrow(/tour_links_from_to_unique/);

    const hotspot = (kind: string, observationId: string | null, label: string | null) =>
      pool.query(
        `INSERT INTO hotspots (id, node_id, kind, observation_id, anchor, label_override) VALUES ($1, $2, $3, $4, $5, $6)`,
        [uuidv7(), n1, kind, observationId, JSON.stringify({ kind: 'image', x: 0.1, y: 0.2 }), label],
      );
    await expect(hotspot('observation', null, null)).rejects.toThrow(/hotspots_observation_needs_id/);
    await expect(hotspot('info', null, null)).rejects.toThrow(/hotspots_info_needs_label/);
    await expect(hotspot('info', null, L('Info', 'Bilgi'))).resolves.toBeDefined();
  });

  it('keeps sort_index unique within a tour', async () => {
    const tourId = await insertTour({ version: 11 });
    const insert = () =>
      pool.query(
        `INSERT INTO tour_nodes (id, tour_id, media_asset_id, projection, caption, sort_index) VALUES ($1, $2, $3, 'flat', $4, 0)`,
        [uuidv7(), tourId, mediaId, L('Stop', 'Durak')],
      );
    await insert();
    await expect(insert()).rejects.toThrow(/tour_nodes_tour_id_sort_index_unique/);
  });
});
