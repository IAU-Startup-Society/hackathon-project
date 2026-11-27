/** Tour reads and writes (06 §4.8). Plain parameterised SQL like the places repository. */
import { Inject, Injectable } from '@nestjs/common';
import type { LocalizedText, TourAnchor, TourKind, TourNodeProjection } from '@accesslens/contracts';
import pg from 'pg';
import { uuidv7 } from '../common/ids.js';
import { PG_POOL } from '../db/database.js';

export interface TourRow {
  id: string;
  place_id: string;
  place_name: string;
  kind: string;
  title: LocalizedText;
  status: string;
  version: number;
  start_node_id: string | null;
  capture_permission: string;
  is_fixture: boolean;
  created_by: string | null;
  published_at: Date | null;
}

export interface TourSummaryRow extends TourRow {
  stop_count: number;
}

export interface NodeRow {
  id: string;
  sort_index: number;
  caption: LocalizedText;
  checkpoint_id: string | null;
  checkpoint_type: string | null;
  checkpoint_name: string | null;
  floor_label: string | null;
  projection: string;
  initial_yaw_deg: number;
  initial_pitch_deg: number;
  horizontal_fov_deg: number | null;
  north_offset_deg: number | null;
  media_id: string;
  media_width: number | null;
  media_height: number | null;
  media_status: string;
  media_metadata_stripped: boolean;
  media_redaction_status: string;
}

export interface LinkRow {
  id: string;
  from_node_id: string;
  to_node_id: string;
  label: LocalizedText;
  anchor: TourAnchor;
  checkpoint_connection_id: string | null;
  connection_mode: string | null;
}

export interface HotspotRow {
  id: string;
  node_id: string;
  kind: string;
  anchor: TourAnchor;
  label_override: LocalizedText | null;
  observation_id: string | null;
  obs_place_id: string | null;
  obs_checkpoint_id: string | null;
  obs_feature_type: string | null;
  obs_attributes: Record<string, unknown> | null;
  obs_verification_level: string | null;
  obs_visibility: string | null;
  obs_observed_at: Date | null;
  obs_published_at: Date | null;
  obs_is_fixture: boolean | null;
}

export interface MediaForNode {
  id: string;
  owner_id: string;
  kind: string;
  status: string;
  deleted_at: Date | null;
}

export interface ObservationForHotspot {
  id: string;
  place_id: string | null;
  visibility: string;
  created_by: string;
}

const TOUR_COLUMNS = `t.id, t.place_id, p.name AS place_name, t.kind, t.title, t.status, t.version, t.start_node_id,
  t.capture_permission, t.is_fixture, t.created_by, t.published_at`;

type Queryable = Pick<pg.Pool, 'query'> | pg.PoolClient;

@Injectable()
export class ToursRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  async publishedOf(placeId: string, includeFixtures: boolean): Promise<TourSummaryRow[]> {
    const { rows } = await this.pool.query<TourSummaryRow>(
      `SELECT ${TOUR_COLUMNS}, (SELECT count(*)::int FROM tour_nodes n WHERE n.tour_id = t.id) AS stop_count
       FROM tours t JOIN places p ON p.id = t.place_id
       WHERE t.place_id = $1 AND t.status = 'published' AND ($2::boolean OR NOT t.is_fixture)
       ORDER BY t.published_at DESC, t.id`,
      [placeId, includeFixtures],
    );
    return rows;
  }

  async findTour(id: string, db: Queryable = this.pool, forUpdate = false): Promise<TourRow | null> {
    const { rows } = await db.query<TourRow>(
      `SELECT ${TOUR_COLUMNS} FROM tours t JOIN places p ON p.id = t.place_id WHERE t.id = $1 ${forUpdate ? 'FOR UPDATE OF t' : ''}`,
      [id],
    );
    return rows[0] ?? null;
  }

  async nodesOf(tourId: string, db: Queryable = this.pool): Promise<NodeRow[]> {
    const { rows } = await db.query<NodeRow>(
      `SELECT n.id, n.sort_index, n.caption, n.checkpoint_id, c.type AS checkpoint_type, c.name AS checkpoint_name,
              COALESCE(f.label, cf.label) AS floor_label, n.projection, n.initial_yaw_deg, n.initial_pitch_deg,
              n.horizontal_fov_deg, n.north_offset_deg,
              m.id AS media_id, m.width AS media_width, m.height AS media_height, m.status AS media_status,
              m.metadata_stripped AS media_metadata_stripped, m.redaction_status AS media_redaction_status
       FROM tour_nodes n
       JOIN media_assets m ON m.id = n.media_asset_id
       LEFT JOIN checkpoints c ON c.id = n.checkpoint_id
       LEFT JOIN place_floors f ON f.id = n.floor_id
       LEFT JOIN place_floors cf ON cf.id = c.floor_id
       WHERE n.tour_id = $1
       ORDER BY n.sort_index, n.id`,
      [tourId],
    );
    return rows;
  }

  async linksOf(tourId: string): Promise<LinkRow[]> {
    const { rows } = await this.pool.query<LinkRow>(
      `SELECT l.id, l.from_node_id, l.to_node_id, l.label, l.anchor, l.checkpoint_connection_id, cc.mode AS connection_mode
       FROM tour_links l LEFT JOIN checkpoint_connections cc ON cc.id = l.checkpoint_connection_id
       WHERE l.tour_id = $1`,
      [tourId],
    );
    return rows;
  }

  async hotspotsOf(tourId: string, db: Queryable = this.pool): Promise<HotspotRow[]> {
    const { rows } = await db.query<HotspotRow>(
      `SELECT h.id, h.node_id, h.kind, h.anchor, h.label_override, h.observation_id,
              o.place_id AS obs_place_id, o.checkpoint_id AS obs_checkpoint_id, o.feature_type AS obs_feature_type,
              o.attributes AS obs_attributes, o.verification_level AS obs_verification_level,
              o.visibility AS obs_visibility, o.observed_at AS obs_observed_at, o.published_at AS obs_published_at,
              o.is_fixture AS obs_is_fixture
       FROM hotspots h
       JOIN tour_nodes n ON n.id = h.node_id
       LEFT JOIN observations o ON o.id = h.observation_id
       WHERE n.tour_id = $1`,
      [tourId],
    );
    return rows;
  }

  async nextVersion(placeId: string, kind: TourKind): Promise<number> {
    const { rows } = await this.pool.query<{ v: number }>(
      `SELECT COALESCE(max(version), 0)::int + 1 AS v FROM tours WHERE place_id = $1 AND kind = $2`,
      [placeId, kind],
    );
    return rows[0]!.v;
  }

  async insertTour(t: {
    placeId: string;
    kind: TourKind;
    title: LocalizedText;
    version: number;
    capturePermission: string;
    isFixture: boolean;
    createdBy: string;
  }): Promise<string> {
    const id = uuidv7();
    await this.pool.query(
      `INSERT INTO tours (id, place_id, kind, title, version, capture_permission, is_fixture, created_by)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [id, t.placeId, t.kind, JSON.stringify(t.title), t.version, t.capturePermission, t.isFixture, t.createdBy],
    );
    return id;
  }

  async findMedia(id: string): Promise<MediaForNode | null> {
    const { rows } = await this.pool.query<MediaForNode>(
      `SELECT id, owner_id, kind, status, deleted_at FROM media_assets WHERE id = $1`,
      [id],
    );
    return rows[0] ?? null;
  }

  async findObservation(id: string): Promise<ObservationForHotspot | null> {
    const { rows } = await this.pool.query<ObservationForHotspot>(
      `SELECT id, place_id, visibility, created_by FROM observations WHERE id = $1`,
      [id],
    );
    return rows[0] ?? null;
  }

  async findNode(tourId: string, nodeId: string): Promise<{ id: string; projection: TourNodeProjection } | null> {
    const { rows } = await this.pool.query<{ id: string; projection: TourNodeProjection }>(
      `SELECT id, projection FROM tour_nodes WHERE id = $1 AND tour_id = $2`,
      [nodeId, tourId],
    );
    return rows[0] ?? null;
  }

  async maxSortIndex(tourId: string): Promise<number | null> {
    const { rows } = await this.pool.query<{ m: number | null }>(
      `SELECT max(sort_index)::int AS m FROM tour_nodes WHERE tour_id = $1`,
      [tourId],
    );
    return rows[0]!.m;
  }

  async insertNode(n: {
    tourId: string;
    checkpointId: string | null;
    floorId: string | null;
    mediaId: string;
    projection: TourNodeProjection;
    caption: LocalizedText;
    sortIndex: number;
    initialYawDeg: number;
    initialPitchDeg: number;
    horizontalFovDeg: number | null;
    northOffsetDeg: number | null;
  }): Promise<string> {
    const id = uuidv7();
    await this.pool.query(
      `INSERT INTO tour_nodes (id, tour_id, checkpoint_id, floor_id, media_asset_id, projection, caption, sort_index,
                               initial_yaw_deg, initial_pitch_deg, horizontal_fov_deg, north_offset_deg)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)`,
      [
        id,
        n.tourId,
        n.checkpointId,
        n.floorId,
        n.mediaId,
        n.projection,
        JSON.stringify(n.caption),
        n.sortIndex,
        n.initialYawDeg,
        n.initialPitchDeg,
        n.horizontalFovDeg,
        n.northOffsetDeg,
      ],
    );
    return id;
  }

  async insertLink(l: {
    tourId: string;
    fromNodeId: string;
    toNodeId: string;
    label: LocalizedText;
    anchor: TourAnchor;
    checkpointConnectionId: string | null;
  }): Promise<string | null> {
    const id = uuidv7();
    const { rows } = await this.pool.query<{ id: string }>(
      `INSERT INTO tour_links (id, tour_id, from_node_id, to_node_id, label, anchor, checkpoint_connection_id)
       VALUES ($1, $2, $3, $4, $5, $6, $7)
       ON CONFLICT (from_node_id, to_node_id) DO NOTHING RETURNING id`,
      [id, l.tourId, l.fromNodeId, l.toNodeId, JSON.stringify(l.label), JSON.stringify(l.anchor), l.checkpointConnectionId],
    );
    return rows[0]?.id ?? null;
  }

  async insertHotspot(h: {
    nodeId: string;
    kind: string;
    observationId: string | null;
    anchor: TourAnchor;
    label: LocalizedText | null;
    createdBy: string;
  }): Promise<string> {
    const id = uuidv7();
    await this.pool.query(
      `INSERT INTO hotspots (id, node_id, kind, observation_id, anchor, label_override, created_by)
       VALUES ($1, $2, $3, $4, $5, $6, $7)`,
      [id, h.nodeId, h.kind, h.observationId, JSON.stringify(h.anchor), h.label ? JSON.stringify(h.label) : null, h.createdBy],
    );
    return id;
  }

  /**
   * Publication in one transaction: archive the place's previously published tour of this kind,
   * publish this one, and make its node media public. The contributor's attestation is the manual
   * redaction review for the hackathon (10 §6), recorded as `redaction_status = 'reviewed'`;
   * the `public_media_is_clean` constraint still guards every row (06 §5).
   */
  async publish(
    client: pg.PoolClient,
    tour: { id: string; placeId: string; kind: string; startNodeId: string; mediaIds: string[] },
  ): Promise<void> {
    await client.query(
      `UPDATE tours SET status = 'archived' WHERE place_id = $1 AND kind = $2 AND status = 'published' AND id <> $3`,
      [tour.placeId, tour.kind, tour.id],
    );
    await client.query(
      `UPDATE tours SET status = 'published', published_at = now(), start_node_id = $2 WHERE id = $1`,
      [tour.id, tour.startNodeId],
    );
    await client.query(
      `UPDATE media_assets SET redaction_status = 'reviewed', visibility = 'public', place_id = COALESCE(place_id, $2)
       WHERE id = ANY($1::uuid[])`,
      [tour.mediaIds, tour.placeId],
    );
  }

  async transaction<T>(fn: (client: pg.PoolClient) => Promise<T>): Promise<T> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const out = await fn(client);
      await client.query('COMMIT');
      return out;
    } catch (e) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }

  /** Published media of published, visible tours (for the signed content route). */
  async isMediaOfPublishedTour(mediaId: string): Promise<boolean> {
    const { rows } = await this.pool.query(
      `SELECT 1 FROM tour_nodes n JOIN tours t ON t.id = n.tour_id
       WHERE n.media_asset_id = $1 AND t.status = 'published' LIMIT 1`,
      [mediaId],
    );
    return rows.length > 0;
  }
}
