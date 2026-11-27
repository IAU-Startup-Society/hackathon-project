/**
 * Checkpoint and connection writes (06 §4.3). Spatial columns use raw SQL, longitude first in
 * ST_MakePoint (ADR-004).
 */
import { Inject, Injectable } from '@nestjs/common';
import type { CheckpointType, ConnectionMode } from '@accesslens/contracts';
import pg from 'pg';
import { uuidv7 } from '../common/ids.js';
import { PG_POOL } from '../db/database.js';
import type { CheckpointRow } from '../places/places.repository.js';

export interface ConnectionRow {
  id: string;
  place_id: string;
  from_checkpoint_id: string;
  to_checkpoint_id: string;
  mode: string;
  is_bidirectional: boolean;
  note: string | null;
  /** Migration 0008. */
  length_m: number | null;
  length_method: string | null;
}

export interface NewCheckpoint {
  placeId: string;
  floorId: string | null;
  type: CheckpointType;
  name: string;
  isPrimaryEntrance: boolean;
  onMainRoute: boolean;
  location: { lat: number; lon: number; accuracyM: number | null } | null;
  isFixture: boolean;
  createdBy: string;
}

const CHECKPOINT_COLUMNS = `
  c.id, c.place_id, c.type, c.name, c.floor_id, c.is_primary_entrance, c.on_main_route,
  ST_Y(c.location::geometry) AS lat, ST_X(c.location::geometry) AS lon,
  c.location_accuracy_m, c.status, c.is_fixture`;

@Injectable()
export class CheckpointsRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /** Floor id for a level, creating the floor (with `label`) if the place does not have it yet. */
  async ensureFloor(placeId: string, levelIndex: number, label: string): Promise<string> {
    const { rows } = await this.pool.query<{ id: string }>(
      `INSERT INTO place_floors (id, place_id, level_index, label) VALUES ($1, $2, $3, $4)
       ON CONFLICT (place_id, level_index) DO UPDATE SET level_index = EXCLUDED.level_index
       RETURNING id`,
      [uuidv7(), placeId, levelIndex, label],
    );
    return rows[0]!.id;
  }

  async primaryEntranceExists(placeId: string): Promise<boolean> {
    const { rows } = await this.pool.query(
      `SELECT 1 FROM checkpoints WHERE place_id = $1 AND is_primary_entrance`,
      [placeId],
    );
    return rows.length > 0;
  }

  async insertCheckpoint(c: NewCheckpoint): Promise<CheckpointRow> {
    const id = uuidv7();
    const { rows } = await this.pool.query<CheckpointRow>(
      `WITH ins AS (
         INSERT INTO checkpoints (id, place_id, floor_id, type, name, is_primary_entrance, on_main_route,
                                  location, location_accuracy_m, is_fixture, created_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7,
                 CASE WHEN $8::float8 IS NULL THEN NULL ELSE ST_SetSRID(ST_MakePoint($9, $8), 4326)::geography END,
                 $10, $11, $12)
         RETURNING *)
       SELECT ${CHECKPOINT_COLUMNS} FROM ins c`,
      [
        id,
        c.placeId,
        c.floorId,
        c.type,
        c.name,
        c.isPrimaryEntrance,
        c.onMainRoute,
        c.location?.lat ?? null,
        c.location?.lon ?? null,
        c.location?.accuracyM ?? null,
        c.isFixture,
        c.createdBy,
      ],
    );
    return rows[0]!;
  }

  /** Active checkpoints of the place among `ids`. */
  async activeCheckpointsIn(placeId: string, ids: string[]): Promise<CheckpointRow[]> {
    const { rows } = await this.pool.query<CheckpointRow>(
      `SELECT ${CHECKPOINT_COLUMNS} FROM checkpoints c WHERE c.place_id = $1 AND c.id = ANY($2::uuid[]) AND c.status = 'active'`,
      [placeId, ids],
    );
    return rows;
  }

  async connectionsOf(placeId: string): Promise<ConnectionRow[]> {
    const { rows } = await this.pool.query<ConnectionRow>(
      `SELECT id, place_id, from_checkpoint_id, to_checkpoint_id, mode, is_bidirectional, note, length_m, length_method
       FROM checkpoint_connections WHERE place_id = $1 ORDER BY created_at, id`,
      [placeId],
    );
    return rows;
  }

  async findConnection(id: string): Promise<ConnectionRow | null> {
    const { rows } = await this.pool.query<ConnectionRow>(
      `SELECT id, place_id, from_checkpoint_id, to_checkpoint_id, mode, is_bidirectional, note, length_m, length_method
       FROM checkpoint_connections WHERE id = $1`,
      [id],
    );
    return rows[0] ?? null;
  }

  /** Returns null when the same (from, to, mode) connection already exists. */
  async insertConnection(c: {
    placeId: string;
    fromCheckpointId: string;
    toCheckpointId: string;
    mode: ConnectionMode;
    isBidirectional: boolean;
    note: string | null;
    lengthM?: number | null;
    lengthMethod?: string | null;
    createdBy: string;
  }): Promise<ConnectionRow | null> {
    const { rows } = await this.pool.query<ConnectionRow>(
      `INSERT INTO checkpoint_connections (id, place_id, from_checkpoint_id, to_checkpoint_id, mode, is_bidirectional, note, created_by, length_m, length_method)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
       ON CONFLICT (from_checkpoint_id, to_checkpoint_id, mode) DO NOTHING
       RETURNING id, place_id, from_checkpoint_id, to_checkpoint_id, mode, is_bidirectional, note, length_m, length_method`,
      [uuidv7(), c.placeId, c.fromCheckpointId, c.toCheckpointId, c.mode, c.isBidirectional, c.note, c.createdBy, c.lengthM ?? null, c.lengthMethod ?? null],
    );
    return rows[0] ?? null;
  }
}
