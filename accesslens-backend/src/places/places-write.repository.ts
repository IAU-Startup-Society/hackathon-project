/**
 * Place creation SQL (P02-T19, ADR-021). Owned by Phase 02 as separate files inside places/
 * (PARALLEL-WORK §2). Coordinates: ST_MakePoint takes LONGITUDE FIRST.
 */
import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../db/database.js';

export interface DuplicateRow {
  id: string;
  name: string;
  category: string;
  lat: number;
  lon: number;
  distance_m: number;
}

export interface NewPlace {
  id: string;
  name: string;
  category: string;
  lat: number;
  lon: number;
  accuracyM: number | null;
  source: string;
  addressText: string | null;
  createdBy: string;
  externalRef: { provider: 'apple_maps'; id: string } | null;
}

@Injectable()
export class PlacesWriteRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /** Active places within `radiusM` of the point, nearest first (06 §6.1). */
  async nearby(lat: number, lon: number, radiusM: number, includeFixtures: boolean): Promise<DuplicateRow[]> {
    const { rows } = await this.pool.query<DuplicateRow>(
      `SELECT p.id, p.name, p.category,
              ST_Y(p.location::geometry) AS lat, ST_X(p.location::geometry) AS lon,
              ST_Distance(p.location, ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography) AS distance_m
       FROM places p
       WHERE p.status = 'active' AND ($4 OR NOT p.is_fixture)
         AND ST_DWithin(p.location, ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography, $3)
       ORDER BY distance_m
       LIMIT 10`,
      [lat, lon, radiusM, includeFixtures],
    );
    return rows;
  }

  /** One place as a duplicate candidate, with its distance from the point. */
  async candidate(id: string, lat: number, lon: number): Promise<DuplicateRow | null> {
    const { rows } = await this.pool.query<DuplicateRow>(
      `SELECT p.id, p.name, p.category,
              ST_Y(p.location::geometry) AS lat, ST_X(p.location::geometry) AS lon,
              ST_Distance(p.location, ST_SetSRID(ST_MakePoint($3, $2), 4326)::geography) AS distance_m
       FROM places p WHERE p.id = $1 AND p.status = 'active'`,
      [id, lat, lon],
    );
    return rows[0] ?? null;
  }

  /** Is this Apple Maps id already linked to a place? */
  async placeForExternalRef(provider: string, externalId: string): Promise<string | null> {
    const { rows } = await this.pool.query<{ place_id: string }>(
      `SELECT place_id FROM place_external_refs WHERE provider = $1 AND external_id = $2`,
      [provider, externalId],
    );
    return rows[0]?.place_id ?? null;
  }

  async insert(p: NewPlace): Promise<void> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      await client.query(
        `INSERT INTO places (id, name, category, location, location_accuracy_m, location_source, address_text, created_by, is_fixture)
         VALUES ($1, $2, $3, ST_SetSRID(ST_MakePoint($5, $4), 4326)::geography, $6, $7, $8, $9, false)`,
        [p.id, p.name, p.category, p.lat, p.lon, p.accuracyM, p.source, p.addressText, p.createdBy],
      );
      if (p.externalRef) {
        // Only the identifier is stored — never MapKit names or other MapKit data (ADR-011).
        await client.query(
          `INSERT INTO place_external_refs (place_id, provider, external_id, retrieved_at) VALUES ($1, $2, $3, now())`,
          [p.id, p.externalRef.provider, p.externalRef.id],
        );
      }
      await client.query('COMMIT');
    } catch (e) {
      await client.query('ROLLBACK');
      throw e;
    } finally {
      client.release();
    }
  }
}
