/**
 * Idempotent seed (P01-T09): FX-01 fixture place (non-production only) and the
 * real pilot place(s) from seed/pilot/pilot-place.json when the founder has provided it.
 * Row ids are derived from stable keys, so every run upserts the same rows.
 */
import type pg from 'pg';
import { stableUuid } from '../common/ids.js';
import { FX01 } from './fixtures.js';
import { readPilotFile, type SeedPlace } from './pilot-file.js';

export interface SeedOptions {
  appEnv: string;
  pilotFile: string;
  log?: (line: string) => void;
}

export interface SeedResult {
  fixturePlaceIds: string[];
  pilotPlaceIds: string[];
  pilotPending: boolean;
}

export async function seedDatabase(pool: pg.Pool, opts: SeedOptions): Promise<SeedResult> {
  const log = opts.log ?? (() => {});
  const result: SeedResult = { fixturePlaceIds: [], pilotPlaceIds: [], pilotPending: false };

  // Read and validate before touching the database.
  const pilot = await readPilotFile(opts.pilotFile);

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    if (opts.appEnv === 'production') {
      log('Skipping fixtures: APP_ENV=production (06 §5).');
    } else {
      result.fixturePlaceIds.push(await upsertPlace(client, FX01, true));
      log(`Fixture place: ${FX01.name} (${result.fixturePlaceIds[0]}) — is_fixture = true`);
    }

    if (pilot) {
      for (const place of pilot.places) {
        const id = await upsertPlace(client, place, false);
        result.pilotPlaceIds.push(id);
        log(`Pilot place: ${place.name} (${id}) with ${place.checkpoints.length} checkpoint(s)`);
      }
    } else {
      result.pilotPending = true;
      log(
        `Pilot place skipped: ${opts.pilotFile} not found. Real pilot data (name, checkpoints, ` +
          'coordinates) is pending from the founder; copy seed/pilot/pilot-place.example.json and fill it in.',
      );
    }

    await client.query('COMMIT');
  } catch (e) {
    await client.query('ROLLBACK');
    throw e;
  } finally {
    client.release();
  }
  return result;
}

async function upsertPlace(client: pg.PoolClient, place: SeedPlace, isFixture: boolean): Promise<string> {
  const placeId = stableUuid(`place:${place.key}`);
  await client.query(
    `INSERT INTO places (id, name, category, location, location_accuracy_m, location_source,
                         address_text, status, is_fixture)
     VALUES ($1, $2, $3, ST_SetSRID(ST_MakePoint($4, $5), 4326)::geography, $6, $9, $7, 'active', $8)
     ON CONFLICT (id) DO UPDATE SET
       name = EXCLUDED.name, category = EXCLUDED.category, location = EXCLUDED.location,
       location_accuracy_m = EXCLUDED.location_accuracy_m, location_source = EXCLUDED.location_source,
       address_text = EXCLUDED.address_text, status = 'active', is_fixture = EXCLUDED.is_fixture, updated_at = now()`,
    [
      placeId,
      place.name,
      place.category,
      place.location.lon, // ST_MakePoint takes longitude first (06 §6)
      place.location.lat,
      place.locationAccuracyM ?? null,
      place.addressText ?? null,
      isFixture,
      place.locationSource ?? 'map_pin',
    ],
  );

  const floorIds = new Map<number, string>();
  for (const floor of place.floors ?? []) {
    const floorId = stableUuid(`floor:${place.key}:${floor.levelIndex}`);
    floorIds.set(floor.levelIndex, floorId);
    await client.query(
      `INSERT INTO place_floors (id, place_id, level_index, label) VALUES ($1, $2, $3, $4)
       ON CONFLICT (id) DO UPDATE SET label = EXCLUDED.label`,
      [floorId, placeId, floor.levelIndex, floor.label],
    );
  }

  // Clear the primary flag first so moving it between checkpoints never trips one_primary_entrance.
  await client.query('UPDATE checkpoints SET is_primary_entrance = false WHERE place_id = $1', [placeId]);

  const checkpointIds: string[] = [];
  for (const cp of place.checkpoints) {
    const cpId = stableUuid(`checkpoint:${place.key}:${cp.key}`);
    checkpointIds.push(cpId);
    await client.query(
      `INSERT INTO checkpoints (id, place_id, floor_id, type, name, is_primary_entrance, on_main_route,
                                location, location_accuracy_m, status, is_fixture)
       VALUES ($1, $2, $3, $4, $5, $6, $7,
               CASE WHEN $8::float8 IS NULL THEN NULL
                    ELSE ST_SetSRID(ST_MakePoint($8::float8, $9::float8), 4326)::geography END,
               $10, 'active', $11)
       ON CONFLICT (id) DO UPDATE SET
         floor_id = EXCLUDED.floor_id, type = EXCLUDED.type, name = EXCLUDED.name,
         is_primary_entrance = EXCLUDED.is_primary_entrance, on_main_route = EXCLUDED.on_main_route,
         location = EXCLUDED.location, location_accuracy_m = EXCLUDED.location_accuracy_m,
         status = 'active', is_fixture = EXCLUDED.is_fixture`,
      [
        cpId,
        placeId,
        cp.levelIndex !== undefined ? (floorIds.get(cp.levelIndex) ?? null) : null,
        cp.type,
        cp.name,
        cp.isPrimaryEntrance ?? false,
        cp.onMainRoute ?? true,
        cp.location?.lon ?? null,
        cp.location?.lat ?? null,
        cp.locationAccuracyM ?? null,
        isFixture,
      ],
    );
  }

  // Checkpoints removed from the seed file are archived, not deleted (observations may reference them later).
  await client.query(
    `UPDATE checkpoints SET status = 'archived' WHERE place_id = $1 AND NOT (id = ANY($2::uuid[]))`,
    [placeId, checkpointIds],
  );

  return placeId;
}
