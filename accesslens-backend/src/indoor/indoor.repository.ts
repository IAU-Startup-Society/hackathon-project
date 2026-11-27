/**
 * SQL for the indoor platform (migration 0008): graph versions, connection evidence, reports.
 */
import { Inject, Injectable } from '@nestjs/common';
import type { IndoorGraphEdge, IndoorGraphNode } from '@accesslens/contracts';
import type { EngineObservation, EvidenceTier } from '@accesslens/engine';
import pg from 'pg';
import { uuidv7 } from '../common/ids.js';
import { PG_POOL } from '../db/database.js';

export interface GraphSnapshot {
  nodes: IndoorGraphNode[];
  edges: IndoorGraphEdge[];
}

export interface GraphVersionRow {
  id: string;
  place_id: string;
  version: number;
  snapshot: GraphSnapshot;
  node_count: number;
  edge_count: number;
  note: string | null;
  restored_from: number | null;
  is_fixture: boolean;
  published_at: Date;
}

export interface ReportRow {
  id: string;
  place_id: string;
  checkpoint_id: string | null;
  connection_id: string | null;
  category: string;
  note: string | null;
  state: string;
  is_test: boolean;
  corroborations: number;
  reported_by: string;
  confirmed_at: Date | null;
  resolved_at: Date | null;
  recheck_after: Date;
  updated_at: Date;
  created_at: Date;
}

export interface EvidenceRow {
  id: string;
  connection_id: string;
  feature_type: string;
  attributes: Record<string, unknown>;
  visibility: string;
  observed_at: Date;
}

export interface MeasurementRow {
  id: string;
  observation_id: string;
  quantity: string;
  value: string;
  unit: string;
  method: string;
  uncertainty: string | null;
  measured_at: Date;
}

const REPORT_COLUMNS = `id, place_id, checkpoint_id, connection_id, category, note, state, is_test, corroborations,
  reported_by, confirmed_at, resolved_at, recheck_after, updated_at, created_at`;

const verifierTier = (role: string): EvidenceTier => (role === 'verifier' || role === 'admin' ? 4 : 2);

@Injectable()
export class IndoorRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  // ── Graph ──────────────────────────────────────────────────────────────────

  async latestVersion(placeId: string): Promise<GraphVersionRow | null> {
    const { rows } = await this.pool.query<GraphVersionRow>(
      `SELECT id, place_id, version, snapshot, node_count, edge_count, note, restored_from, is_fixture, published_at
       FROM place_graph_versions WHERE place_id = $1 ORDER BY version DESC LIMIT 1`,
      [placeId],
    );
    return rows[0] ?? null;
  }

  async versions(placeId: string): Promise<GraphVersionRow[]> {
    const { rows } = await this.pool.query<GraphVersionRow>(
      `SELECT id, place_id, version, '{}'::jsonb AS snapshot, node_count, edge_count, note, restored_from, is_fixture, published_at
       FROM place_graph_versions WHERE place_id = $1 ORDER BY version DESC LIMIT 100`,
      [placeId],
    );
    return rows;
  }

  /**
   * One transaction: lock the place, build (or restore) the snapshot, insert version max+1 and publish
   * the place's pending contributor-confirmed connection evidence for the snapshot's connections.
   * Returns null when there is nothing to publish (no active checkpoints / unknown restore version).
   */
  async publish(p: { placeId: string; isFixture: boolean; note: string | null; restoreVersion: number | null; userId: string }): Promise<{ row: GraphVersionRow; publishedEvidence: number } | null> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      await client.query('SELECT id FROM places WHERE id = $1 FOR UPDATE', [p.placeId]);
      let snapshot: GraphSnapshot;
      if (p.restoreVersion !== null) {
        const { rows } = await client.query<{ snapshot: GraphSnapshot }>(
          'SELECT snapshot FROM place_graph_versions WHERE place_id = $1 AND version = $2',
          [p.placeId, p.restoreVersion],
        );
        if (!rows[0]) {
          await client.query('ROLLBACK');
          return null;
        }
        snapshot = rows[0].snapshot;
      } else {
        snapshot = await this.currentSnapshot(client, p.placeId);
        if (snapshot.nodes.length === 0) {
          await client.query('ROLLBACK');
          return null;
        }
      }
      const { rows: next } = await client.query<{ v: number }>(
        'SELECT COALESCE(MAX(version), 0) + 1 AS v FROM place_graph_versions WHERE place_id = $1',
        [p.placeId],
      );
      const { rows } = await client.query<GraphVersionRow>(
        `INSERT INTO place_graph_versions (id, place_id, version, snapshot, node_count, edge_count, note, restored_from, is_fixture, published_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
         RETURNING id, place_id, version, snapshot, node_count, edge_count, note, restored_from, is_fixture, published_at`,
        [uuidv7(), p.placeId, next[0]!.v, JSON.stringify(snapshot), snapshot.nodes.length, snapshot.edges.length, p.note, p.restoreVersion, p.isFixture, p.userId],
      );
      let publishedEvidence = 0;
      if (p.restoreVersion === null && snapshot.edges.length > 0) {
        const res = await client.query(
          `UPDATE observations SET visibility = 'published', published_at = now(), updated_at = now()
           WHERE place_id = $1 AND connection_id = ANY($2::uuid[]) AND visibility = 'private'
             AND review_state IN ('confirmed', 'corrected') AND confirmed_by IS NOT NULL`,
          [p.placeId, snapshot.edges.map((e) => e.connectionId)],
        );
        publishedEvidence = res.rowCount ?? 0;
      }
      await client.query('COMMIT');
      return { row: rows[0]!, publishedEvidence };
    } catch (e) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }

  private async currentSnapshot(client: pg.PoolClient, placeId: string): Promise<GraphSnapshot> {
    const { rows: nodes } = await client.query<{ id: string; type: string; name: string; floor_id: string | null; level_index: number | null; label: string | null; is_primary_entrance: boolean }>(
      `SELECT c.id, c.type, c.name, c.floor_id, f.level_index, f.label, c.is_primary_entrance
       FROM checkpoints c LEFT JOIN place_floors f ON f.id = c.floor_id
       WHERE c.place_id = $1 AND c.status = 'active' ORDER BY c.id`,
      [placeId],
    );
    const active = new Set(nodes.map((n) => n.id));
    const { rows: edges } = await client.query<{ id: string; from_checkpoint_id: string; to_checkpoint_id: string; mode: string; is_bidirectional: boolean; length_m: number | null; length_method: string | null }>(
      `SELECT id, from_checkpoint_id, to_checkpoint_id, mode, is_bidirectional, length_m, length_method
       FROM checkpoint_connections WHERE place_id = $1 ORDER BY id`,
      [placeId],
    );
    return {
      nodes: nodes.map((n) => ({
        checkpointId: n.id,
        type: n.type as IndoorGraphNode['type'],
        name: n.name,
        floorId: n.floor_id,
        floorLevel: n.level_index,
        floorLabel: n.label,
        isPrimaryEntrance: n.is_primary_entrance,
      })),
      edges: edges
        .filter((e) => active.has(e.from_checkpoint_id) && active.has(e.to_checkpoint_id))
        .map((e) => ({
          connectionId: e.id,
          fromCheckpointId: e.from_checkpoint_id,
          toCheckpointId: e.to_checkpoint_id,
          mode: e.mode as IndoorGraphEdge['mode'],
          isBidirectional: e.is_bidirectional,
          lengthM: e.length_m,
          lengthMethod: e.length_method as IndoorGraphEdge['lengthMethod'],
        })),
    };
  }

  /** Connections (of these ids) with at least one published, reviewed observation. */
  async connectionsWithEvidence(placeId: string, connectionIds: string[]): Promise<Set<string>> {
    if (connectionIds.length === 0) return new Set();
    const { rows } = await this.pool.query<{ connection_id: string }>(
      `SELECT DISTINCT connection_id FROM observations
       WHERE place_id = $1 AND connection_id = ANY($2::uuid[]) AND visibility = 'published' AND review_state IN ('confirmed', 'corrected')`,
      [placeId, connectionIds],
    );
    return new Set(rows.map((r) => r.connection_id));
  }

  /** First stop of the newest published tour of the place per checkpoint. */
  async tourStops(placeId: string, includeFixtures: boolean): Promise<Map<string, { tourId: string; nodeId: string }>> {
    const { rows } = await this.pool.query<{ checkpoint_id: string; tour_id: string; node_id: string }>(
      `WITH t AS (
         SELECT id FROM tours WHERE place_id = $1 AND status = 'published' AND ($2::boolean OR NOT is_fixture)
         ORDER BY published_at DESC NULLS LAST, id DESC LIMIT 1)
       SELECT DISTINCT ON (n.checkpoint_id) n.checkpoint_id, n.tour_id, n.id AS node_id
       FROM tour_nodes n JOIN t ON t.id = n.tour_id
       WHERE n.checkpoint_id IS NOT NULL ORDER BY n.checkpoint_id, n.sort_index, n.id`,
      [placeId, includeFixtures],
    );
    return new Map(rows.map((r) => [r.checkpoint_id, { tourId: r.tour_id, nodeId: r.node_id }]));
  }

  // ── Evidence for routing ───────────────────────────────────────────────────

  /**
   * Published, human-reviewed observations of the place for routing. Observations on a connection
   * are returned with `checkpointId = edge:<connectionId>` (the engine's connection bucket).
   */
  async routeObservations(placeId: string, includeFixtures: boolean, bucketOf: (connectionId: string) => string): Promise<EngineObservation[]> {
    const { rows: obs } = await this.pool.query<{
      id: string; checkpoint_id: string | null; connection_id: string | null; feature_type: string; attributes: Record<string, unknown>;
      origin: string; review_state: string; visibility: string; temporal_class: string; verification_level: string;
      observed_at: Date; valid_until: Date | null; superseded_by: string | null;
    }>(
      `SELECT id, checkpoint_id, connection_id, feature_type, attributes, origin, review_state, visibility, temporal_class,
              verification_level, observed_at, valid_until, superseded_by
       FROM observations
       WHERE place_id = $1 AND visibility = 'published' AND review_state IN ('confirmed', 'corrected')
         AND ($2::boolean OR NOT is_fixture) AND (checkpoint_id IS NOT NULL OR connection_id IS NOT NULL)`,
      [placeId, includeFixtures],
    );
    if (obs.length === 0) return [];
    const ids = obs.map((o) => o.id);
    const [ms, vs] = await Promise.all([
      this.pool.query<MeasurementRow>(
        `SELECT id, observation_id, quantity, value::text AS value, unit, method, uncertainty::text AS uncertainty, measured_at
         FROM measurements WHERE observation_id = ANY($1::uuid[])`,
        [ids],
      ),
      this.pool.query<{ id: string; observation_id: string; verdict: string; created_at: Date; role: string }>(
        `SELECT v.id, v.observation_id, v.verdict, v.created_at, u.role
         FROM verifications v JOIN users u ON u.id = v.verifier_id WHERE v.observation_id = ANY($1::uuid[])`,
        [ids],
      ),
    ]);
    const mBy = group(ms.rows, (r) => r.observation_id);
    const vBy = group(vs.rows, (r) => r.observation_id);
    return obs.map((o) => ({
      id: o.id,
      checkpointId: o.connection_id ? bucketOf(o.connection_id) : o.checkpoint_id,
      featureType: o.feature_type,
      attributes: o.attributes,
      origin: o.origin,
      reviewState: o.review_state,
      publicationState: o.visibility,
      temporalClass: o.temporal_class,
      verificationLevel: o.verification_level,
      observedAt: o.observed_at.toISOString(),
      validUntil: o.valid_until?.toISOString() ?? null,
      supersededBy: o.superseded_by,
      measurements: (mBy.get(o.id) ?? []).map(toEngineMeasurement),
      verifications: (vBy.get(o.id) ?? []).map((v) => ({
        id: v.id,
        verdict: v.verdict as EngineObservation['verifications'][number]['verdict'],
        tier: verifierTier(v.role),
        createdAt: v.created_at.toISOString(),
      })),
    }));
  }

  // ── Connection evidence ────────────────────────────────────────────────────

  async connectionOfPlace(placeId: string, connectionId: string): Promise<{ id: string } | null> {
    const { rows } = await this.pool.query<{ id: string }>(
      'SELECT id FROM checkpoint_connections WHERE id = $1 AND place_id = $2',
      [connectionId, placeId],
    );
    return rows[0] ?? null;
  }

  async insertEvidence(e: {
    placeId: string; connectionId: string; featureType: string; attributes: Record<string, unknown>; attributesSchemaVersion: string;
    temporalClass: string; observedAt: Date; userId: string; isFixture: boolean;
    measurement: { quantity: string; value: number; unit: string; method: string; uncertainty: number | null; measuredAt: Date; deviceModel: string | null; note: string | null } | null;
  }): Promise<{ observation: EvidenceRow; measurements: MeasurementRow[] }> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query<EvidenceRow>(
        `INSERT INTO observations (id, place_id, connection_id, feature_type, attributes, attributes_schema_version, origin, review_state,
                                   visibility, verification_level, temporal_class, observed_at, created_by, confirmed_by, confirmed_at, is_fixture)
         VALUES ($1, $2, $3, $4, $5, $6, 'manual', 'confirmed', 'private', 'contributor_confirmed', $7, $8, $9, $9, now(), $10)
         RETURNING id, connection_id, feature_type, attributes, visibility, observed_at`,
        [uuidv7(), e.placeId, e.connectionId, e.featureType, JSON.stringify(e.attributes), e.attributesSchemaVersion, e.temporalClass, e.observedAt, e.userId, e.isFixture],
      );
      const observation = rows[0]!;
      const measurements: MeasurementRow[] = [];
      if (e.measurement) {
        const m = e.measurement;
        const { rows: mr } = await client.query<MeasurementRow>(
          `INSERT INTO measurements (id, observation_id, quantity, value, unit, method, uncertainty, measured_at, measured_by, device_model, note)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
           RETURNING id, observation_id, quantity, value::text AS value, unit, method, uncertainty::text AS uncertainty, measured_at`,
          [uuidv7(), observation.id, m.quantity, m.value, m.unit, m.method, m.uncertainty, m.measuredAt, e.userId, m.deviceModel, m.note],
        );
        measurements.push(mr[0]!);
      }
      await client.query('COMMIT');
      return { observation, measurements };
    } catch (err) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw err;
    } finally {
      client.release();
    }
  }

  async evidenceOf(placeId: string, connectionId: string, includePrivate: boolean): Promise<{ observations: EvidenceRow[]; measurements: Map<string, MeasurementRow[]> }> {
    const { rows } = await this.pool.query<EvidenceRow>(
      `SELECT id, connection_id, feature_type, attributes, visibility, observed_at FROM observations
       WHERE place_id = $1 AND connection_id = $2 AND review_state IN ('confirmed', 'corrected')
         AND (visibility = 'published' OR ($3::boolean AND visibility = 'private'))
       ORDER BY observed_at DESC, id`,
      [placeId, connectionId, includePrivate],
    );
    if (rows.length === 0) return { observations: [], measurements: new Map() };
    const { rows: ms } = await this.pool.query<MeasurementRow>(
      `SELECT id, observation_id, quantity, value::text AS value, unit, method, uncertainty::text AS uncertainty, measured_at
       FROM measurements WHERE observation_id = ANY($1::uuid[]) ORDER BY measured_at, id`,
      [rows.map((r) => r.id)],
    );
    return { observations: rows, measurements: group(ms, (m) => m.observation_id) };
  }

  // ── Reports ────────────────────────────────────────────────────────────────

  async checkpointOfPlace(placeId: string, checkpointId: string): Promise<boolean> {
    const { rows } = await this.pool.query("SELECT 1 FROM checkpoints WHERE id = $1 AND place_id = $2 AND status = 'active'", [checkpointId, placeId]);
    return rows.length > 0;
  }

  /** Corroborates an open report of the same kind on the same spot, or inserts a new one. */
  async createOrCorroborate(r: { placeId: string; checkpointId: string | null; connectionId: string | null; category: string; note: string | null; isTest: boolean; userId: string; recheckHours: number }): Promise<{ row: ReportRow; duplicate: boolean }> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      await client.query('SELECT id FROM places WHERE id = $1 FOR UPDATE', [r.placeId]);
      const { rows: open } = await client.query<ReportRow>(
        `SELECT ${REPORT_COLUMNS} FROM barrier_reports
         WHERE place_id = $1 AND category = $2 AND state IN ('reported', 'confirmed') AND is_test = $5
           AND checkpoint_id IS NOT DISTINCT FROM $3 AND connection_id IS NOT DISTINCT FROM $4
         ORDER BY created_at LIMIT 1`,
        [r.placeId, r.category, r.checkpointId, r.connectionId, r.isTest],
      );
      let row: ReportRow;
      let duplicate = false;
      if (open[0]) {
        duplicate = true;
        // A fresh report of the same condition is evidence it is still there: push the recheck time out.
        const { rows } = await client.query<ReportRow>(
          `UPDATE barrier_reports SET corroborations = corroborations + 1, updated_at = now(),
                  recheck_after = GREATEST(recheck_after, now() + make_interval(hours => $2))
           WHERE id = $1 RETURNING ${REPORT_COLUMNS}`,
          [open[0].id, r.recheckHours],
        );
        row = rows[0]!;
      } else {
        const { rows } = await client.query<ReportRow>(
          `INSERT INTO barrier_reports (id, place_id, checkpoint_id, connection_id, category, note, is_test, reported_by, recheck_after)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, now() + make_interval(hours => $9)) RETURNING ${REPORT_COLUMNS}`,
          [uuidv7(), r.placeId, r.checkpointId, r.connectionId, r.category, r.note, r.isTest, r.userId, r.recheckHours],
        );
        row = rows[0]!;
      }
      await client.query('COMMIT');
      return { row, duplicate };
    } catch (e) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }

  async findReport(id: string): Promise<ReportRow | null> {
    const { rows } = await this.pool.query<ReportRow>(`SELECT ${REPORT_COLUMNS} FROM barrier_reports WHERE id = $1`, [id]);
    return rows[0] ?? null;
  }

  /** Applies a review only if the report is still open (optimistic: returns null on a lost race). */
  async review(id: string, action: 'confirm' | 'resolve' | 'reject', userId: string, recheckHours: number): Promise<ReportRow | null> {
    const set =
      action === 'confirm'
        ? `state = 'confirmed', confirmed_at = now(), recheck_after = now() + make_interval(hours => $3)`
        : action === 'resolve'
          ? `state = 'resolved', resolved_at = now()`
          : `state = 'rejected'`;
    const { rows } = await this.pool.query<ReportRow>(
      `UPDATE barrier_reports SET ${set}, reviewed_by = $2, updated_at = now()
       WHERE id = $1 AND state IN ('reported', 'confirmed') RETURNING ${REPORT_COLUMNS}`,
      action === 'confirm' ? [id, userId, recheckHours] : [id, userId],
    );
    return rows[0] ?? null;
  }

  async reportsOf(placeId: string, includeClosed: boolean): Promise<ReportRow[]> {
    const { rows } = await this.pool.query<ReportRow>(
      `SELECT ${REPORT_COLUMNS} FROM barrier_reports
       WHERE place_id = $1 AND (state IN ('reported', 'confirmed') OR ($2::boolean AND updated_at > now() - interval '7 days'))
       ORDER BY created_at DESC, id DESC LIMIT 200`,
      [placeId, includeClosed],
    );
    return rows;
  }

  /** Changes whenever any report of the place changes (count + newest update). */
  async reportsRevision(placeId: string): Promise<string> {
    const { rows } = await this.pool.query<{ n: string; t: Date | null }>(
      'SELECT count(*)::text AS n, max(updated_at) AS t FROM barrier_reports WHERE place_id = $1',
      [placeId],
    );
    const r = rows[0]!;
    return r.t ? `${r.t.toISOString()}#${r.n}` : '0';
  }
}

function toEngineMeasurement(m: MeasurementRow) {
  return {
    id: m.id,
    quantity: m.quantity,
    value: Number(m.value),
    unit: m.unit,
    method: m.method,
    uncertainty: m.uncertainty === null ? null : Number(m.uncertainty),
    measuredAt: m.measured_at.toISOString(),
  };
}

function group<T>(rows: readonly T[], key: (r: T) => string): Map<string, T[]> {
  const m = new Map<string, T[]>();
  for (const r of rows) {
    const k = key(r);
    const list = m.get(k);
    if (list) list.push(r);
    else m.set(k, [r]);
  }
  return m;
}
