/**
 * The spatial repository (ADR-004, 06 §6.1): every query that touches a geography column
 * lives here, as parameterised raw SQL. Coordinates are WGS84; ST_MakePoint/ST_MakeEnvelope
 * take LONGITUDE FIRST; output uses ST_Y = lat, ST_X = lon.
 */
import { Inject, Injectable } from '@nestjs/common';
import type { Bbox, PlaceCategory } from '@accesslens/contracts';
import pg from 'pg';
import { PG_POOL } from '../db/database.js';

export interface PlaceRow {
  id: string;
  name: string;
  category: string;
  lat: number;
  lon: number;
  location_accuracy_m: number | null;
  location_source: string;
  address_text: string | null;
  status: string;
  is_fixture: boolean;
  updated_at: Date;
}

export interface FloorRow {
  id: string;
  level_index: number;
  label: string;
}

export interface CheckpointRow {
  id: string;
  place_id: string;
  type: string;
  name: string;
  floor_id: string | null;
  is_primary_entrance: boolean;
  on_main_route: boolean;
  lat: number | null;
  lon: number | null;
  location_accuracy_m: number | null;
  status: string;
  is_fixture: boolean;
}

const PLACE_COLUMNS = `
  p.id, p.name, p.category,
  ST_Y(p.location::geometry) AS lat, ST_X(p.location::geometry) AS lon,
  p.location_accuracy_m, p.location_source, p.address_text, p.status, p.is_fixture, p.updated_at`;

@Injectable()
export class PlacesRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /**
   * Active places inside a map viewport: minLon ≤ lon ≤ maxLon and minLat ≤ lat ≤ maxLat, edges
   * included. Deliberately PLANAR (geometry), not geography: a lat/lon rectangle cast to
   * geography gets great-circle edges, so boxes ≥ 180° wide raise "antipodal edge" and wide
   * boxes cover the wrong area (deviation from 06 §6.1). `&&` uses places_location_geom_gix.
   * Returns at most `limit + 1` rows so the caller can report truncation.
   */
  async findInBbox(
    bbox: Bbox,
    opts: { category?: PlaceCategory; categories?: readonly PlaceCategory[]; limit: number; includeFixtures: boolean },
  ): Promise<PlaceRow[]> {
    const categories = opts.categories && opts.categories.length > 0 ? [...opts.categories] : opts.category ? [opts.category] : null;
    const { rows } = await this.pool.query<PlaceRow>(
      `SELECT ${PLACE_COLUMNS}
       FROM places p
       WHERE p.status = 'active'
         AND (p.location::geometry) && ST_MakeEnvelope($1, $2, $3, $4, 4326)
         AND ST_Covers(ST_MakeEnvelope($1, $2, $3, $4, 4326), p.location::geometry)
         AND ($5::text[] IS NULL OR p.category = ANY($5::text[]))
         AND ($6::boolean OR NOT p.is_fixture)
       ORDER BY p.name, p.id
       LIMIT $7`,
      [bbox.minLon, bbox.minLat, bbox.maxLon, bbox.maxLat, categories, opts.includeFixtures, opts.limit + 1],
    );
    return rows;
  }

  /**
   * Places (of `ids`) with at least one published tour. Reads the Phase 04 `tours` table directly
   * (no ToursModule import, which would be circular); fixture tours are hidden in production.
   */
  async withPublishedTour(ids: readonly string[], includeFixtures: boolean): Promise<Set<string>> {
    if (ids.length === 0) return new Set();
    const { rows } = await this.pool.query<{ place_id: string }>(
      `SELECT DISTINCT t.place_id FROM tours t
       WHERE t.place_id = ANY($1::uuid[]) AND t.status = 'published' AND ($2::boolean OR NOT t.is_fixture)`,
      [[...ids], includeFixtures],
    );
    return new Set(rows.map((r) => r.place_id));
  }

  /** Visible places by id (hidden places and, in production, fixtures are left out). */
  async findManyByIds(ids: readonly string[], includeFixtures: boolean): Promise<PlaceRow[]> {
    if (ids.length === 0) return [];
    const { rows } = await this.pool.query<PlaceRow>(
      `SELECT ${PLACE_COLUMNS}
       FROM places p
       WHERE p.id = ANY($1::uuid[]) AND p.status <> 'hidden' AND ($2::boolean OR NOT p.is_fixture)
       ORDER BY p.id`,
      [[...ids], includeFixtures],
    );
    return rows;
  }

  /**
   * Name search (07 §4.3): substring or trigram match (pg_trgm, places_name_trgm), best match first;
   * with `near` (lat/lon) ties are broken by distance. LIKE wildcards in `q` are escaped.
   */
  async search(
    q: string,
    opts: { near?: { lat: number; lon: number }; limit: number; includeFixtures: boolean },
  ): Promise<PlaceRow[]> {
    const like = `%${q.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
    const { rows } = await this.pool.query<PlaceRow>(
      `SELECT ${PLACE_COLUMNS}
       FROM places p
       WHERE p.status = 'active'
         AND ($4::boolean OR NOT p.is_fixture)
         AND (p.name ILIKE $2 OR similarity(p.name, $1) > 0.2)
       ORDER BY (p.name ILIKE $2) DESC, similarity(p.name, $1) DESC,
                CASE WHEN $5::float8 IS NULL THEN 0
                     ELSE ST_Distance(p.location, ST_SetSRID(ST_MakePoint($6::float8, $5::float8), 4326)::geography) END,
                p.name, p.id
       LIMIT $3`,
      [q, like, opts.limit, opts.includeFixtures, opts.near?.lat ?? null, opts.near?.lon ?? null],
    );
    return rows;
  }

  /** A place visible to clients (hidden places and, in production, fixtures are not found). */
  async findById(id: string, includeFixtures: boolean): Promise<PlaceRow | null> {
    const { rows } = await this.pool.query<PlaceRow>(
      `SELECT ${PLACE_COLUMNS}
       FROM places p
       WHERE p.id = $1 AND p.status <> 'hidden' AND ($2::boolean OR NOT p.is_fixture)`,
      [id, includeFixtures],
    );
    return rows[0] ?? null;
  }

  async floorsOf(placeId: string): Promise<FloorRow[]> {
    const { rows } = await this.pool.query<FloorRow>(
      `SELECT id, level_index, label FROM place_floors WHERE place_id = $1 ORDER BY level_index`,
      [placeId],
    );
    return rows;
  }

  /** Active checkpoints; primary entrance first, then entrances, then by name. */
  async checkpointsOf(placeId: string): Promise<CheckpointRow[]> {
    const { rows } = await this.pool.query<CheckpointRow>(
      `SELECT c.id, c.place_id, c.type, c.name, c.floor_id, c.is_primary_entrance, c.on_main_route,
              ST_Y(c.location::geometry) AS lat, ST_X(c.location::geometry) AS lon,
              c.location_accuracy_m, c.status, c.is_fixture
       FROM checkpoints c
       WHERE c.place_id = $1 AND c.status = 'active'
       ORDER BY c.is_primary_entrance DESC, (c.type = 'entrance') DESC, c.name, c.id`,
      [placeId],
    );
    return rows;
  }

  /** Used by scans: does this checkpoint exist (and belong to the place, when given)? */
  async checkpointExists(checkpointId: string, placeId: string | undefined, includeFixtures: boolean): Promise<boolean> {
    const { rows } = await this.pool.query(
      `SELECT 1 FROM checkpoints c JOIN places p ON p.id = c.place_id
       WHERE c.id = $1 AND ($2::uuid IS NULL OR c.place_id = $2) AND p.status <> 'hidden'
         AND ($3::boolean OR NOT c.is_fixture)`,
      [checkpointId, placeId ?? null, includeFixtures],
    );
    return rows.length > 0;
  }
}
