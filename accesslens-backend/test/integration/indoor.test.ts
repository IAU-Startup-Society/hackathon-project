/**
 * Indoor platform against the real test database (migration 0008): graph publication and
 * rollback, permissions, connection evidence drafts, profile-aware routing, reports from one
 * client changing another client's route. Synthetic test place only — not real pilot data.
 */
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import {
  CONNECTION_LENGTH_METHODS,
  ConnectionEvidence,
  ConnectionEvidenceList,
  CreateReportResponse,
  GraphVersionList,
  GraphVersionSummary,
  GuestSession,
  IndoorGraph,
  REPORT_CATEGORIES,
  REPORT_STORED_STATES,
  ReportList,
  RouteResponse,
  BarrierReport,
} from '@accesslens/contracts';
import { ROUTE_REASONS as ENGINE_REASONS, ROUTE_REPORT_CATEGORIES, profileFromTemplate } from '@accesslens/engine';
import { ROUTE_REASONS } from '@accesslens/contracts';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../../src/bootstrap.js';
import { uuidv7 } from '../../src/common/ids.js';
import { loadConfig } from '../../src/config/config.js';
import { createPool, runMigrations } from '../../src/db/database.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const url = process.env.TEST_DATABASE_URL;

const wheelchair = () => {
  const p = profileFromTemplate('manual_wheelchair')!;
  return { ...p, parameters: { ...p.parameters, aidClearWidthCm: 80 } };
};
const custom = () => profileFromTemplate('custom')!;

describe.skipIf(!url)('indoor platform API (integration)', () => {
  let pool: pg.Pool;
  let dir: string;
  let app: NestFastifyApplication;
  let inject: ReturnType<typeof injector>;
  let contributor: GuestSession;
  let viewer: GuestSession;
  let other: GuestSession;
  const placeId = uuidv7();
  const bearer = (s: GuestSession) => ({ authorization: `Bearer ${s.accessToken}` });
  const cp: Record<string, string> = {};
  const conn: Record<string, string> = {};

  beforeAll(async () => {
    if (!/\/accesslens_test(_[a-z0-9]+)?(\?|$)/.test(url!)) throw new Error('TEST_DATABASE_URL must point at accesslens_test');
    pool = createPool(url!);
    dir = await mkdtemp(join(tmpdir(), 'accesslens-indoor-'));
    await pool.query('DROP SCHEMA IF EXISTS drizzle CASCADE');
    await pool.query('DROP SCHEMA public CASCADE');
    await pool.query('CREATE SCHEMA public');
    await runMigrations(pool);
    await pool.query(
      `INSERT INTO places (id, name, category, location, location_source, status) VALUES
       ($1, 'Indoor Test Hall', 'education', ST_SetSRID(ST_MakePoint(20.5, 10.5), 4326)::geography, 'map_pin', 'active')`,
      [placeId],
    );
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
    contributor = await guest();
    viewer = await guest();
    other = await guest();
    await pool.query(`UPDATE users SET role = 'contributor' WHERE id = $1`, [contributor.user.id]);

    const create = async (key: string, payload: Record<string, unknown>) => {
      const res = await inject({ method: 'POST', url: `/v1/places/${placeId}/checkpoints`, headers: bearer(contributor), payload });
      expect(res.statusCode).toBe(201);
      cp[key] = res.json().id;
    };
    await create('entrance', { type: 'entrance', name: 'Main entrance', isPrimaryEntrance: true, floorLevelIndex: 0, floorLabel: 'Ground' });
    await create('hall', { type: 'corridor', name: 'Hall', floorLevelIndex: 0 });
    await create('lift0', { type: 'elevator', name: 'Lift (ground)', floorLevelIndex: 0 });
    await create('lift1', { type: 'elevator', name: 'Lift (-1)', floorLevelIndex: -1, floorLabel: '-1' });
    await create('room', { type: 'room', name: 'Room 19', floorLevelIndex: -1 });
    const connect = async (key: string, from: string, to: string, mode: string, extra: Record<string, unknown> = {}) => {
      const res = await inject({
        method: 'POST',
        url: `/v1/places/${placeId}/connections`,
        headers: bearer(contributor),
        payload: { fromCheckpointId: cp[from], toCheckpointId: cp[to], mode, ...extra },
      });
      expect(res.statusCode).toBe(201);
      conn[key] = res.json().id;
    };
    await connect('door', 'entrance', 'hall', 'door', { lengthM: 4, lengthMethod: 'tape_measure' });
    await connect('stairs', 'hall', 'room', 'stairs');
    await connect('toLift', 'hall', 'lift0', 'walkway');
    await connect('lift', 'lift0', 'lift1', 'elevator');
    await connect('fromLift', 'lift1', 'room', 'walkway');
  });

  afterAll(async () => {
    await app?.close();
    await pool?.end();
    if (dir) await rm(dir, { recursive: true, force: true });
  });

  const route = (s: GuestSession, profile: unknown, from = 'entrance', to = 'room') =>
    inject({ method: 'POST', url: `/v1/places/${placeId}/routes`, headers: bearer(s), payload: { fromCheckpointId: cp[from], toCheckpointId: cp[to], profile } });
  const path = (r: RouteResponse) => r.route?.steps.map((s) => s.checkpointId) ?? null;

  it('keeps the database CHECK lists equal to the contract registries, and engine/contract enums in sync', async () => {
    const def = async (table: string, name: string) =>
      (await pool.query<{ def: string }>(`SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint WHERE conrelid = $1::regclass AND conname = $2`, [table, name])).rows[0]!.def;
    for (const c of REPORT_CATEGORIES) expect(await def('barrier_reports', 'barrier_reports_category_check')).toContain(`'${c}'`);
    for (const s of REPORT_STORED_STATES) expect(await def('barrier_reports', 'barrier_reports_state_check')).toContain(`'${s}'`);
    for (const m of CONNECTION_LENGTH_METHODS) expect(await def('checkpoint_connections', 'checkpoint_connections_length_method_check')).toContain(`'${m}'`);
    expect([...ROUTE_REASONS]).toEqual([...ENGINE_REASONS]);
    expect([...REPORT_CATEGORIES]).toEqual([...ROUTE_REPORT_CATEGORIES]);
  });

  it('has no graph before publication, and only contributors can publish', async () => {
    expectProblem(await inject({ method: 'GET', url: `/v1/places/${placeId}/graph`, headers: bearer(viewer) }), 404, 'not_found');
    expectProblem(await route(viewer, custom()), 404, 'not_found');
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/graph/publish`, headers: bearer(viewer), payload: {} }), 403, 'forbidden');
  });

  it('records connection evidence as a private draft until the graph is published', async () => {
    const add = async (key: string, payload: Record<string, unknown>) => {
      const res = await inject({ method: 'POST', url: `/v1/places/${placeId}/connections/${conn[key]}/evidence`, headers: bearer(contributor), payload });
      expect(res.statusCode).toBe(201);
      return expectContract(ConnectionEvidence, res.json());
    };
    const ev = await add('door', { featureType: 'door', attributes: { doorOperation: 'automatic_sliding' }, measurement: { quantity: 'clear_width', value: 95, unit: 'cm', method: 'tape_measure' } });
    expect(ev).toMatchObject({ publicationState: 'private', featureType: 'door' });
    expect(ev.measurements[0]).toMatchObject({ value: 95, usedForResults: true });
    for (const key of ['toLift', 'lift', 'fromLift']) {
      await add(key, { featureType: 'passage', measurement: { quantity: 'clear_width', value: 110, unit: 'cm', method: 'laser_measure' } });
    }
    // A visual estimate is stored but never used.
    const est = await add('fromLift', { featureType: 'passage', measurement: { quantity: 'clear_width', value: 60, unit: 'cm', method: 'visual_estimate' } });
    expect(est.measurements[0]!.usedForResults).toBe(false);
    // Validation: a slope cannot be measured on a door; viewers cannot add evidence.
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/connections/${conn.door}/evidence`, headers: bearer(contributor), payload: { featureType: 'door', measurement: { quantity: 'slope', value: 5, unit: 'percent', method: 'digital_level' } } }), 400, 'validation_failed');
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/connections/${conn.door}/evidence`, headers: bearer(viewer), payload: { featureType: 'door' } }), 403, 'forbidden');
    // Drafts are invisible to viewers.
    const seen = expectContract(ConnectionEvidenceList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/connections/${conn.door}/evidence`, headers: bearer(viewer) })).json());
    expect(seen.items).toEqual([]);
  });

  it('publishes an immutable snapshot with coverage, then lists and restores versions', async () => {
    const res = await inject({ method: 'POST', url: `/v1/places/${placeId}/graph/publish`, headers: bearer(contributor), payload: { note: 'first survey' } });
    expect(res.statusCode).toBe(201);
    const v1 = expectContract(GraphVersionSummary, res.json());
    expect(v1).toMatchObject({ version: 1, nodeCount: 5, edgeCount: 5, restoredFrom: null });

    const graph = expectContract(IndoorGraph, (await inject({ method: 'GET', url: `/v1/places/${placeId}/graph`, headers: bearer(viewer) })).json());
    expect(graph).toMatchObject({ version: 1, geometry: 'schematic', isFixture: false });
    expect(graph.coverage).toEqual({ checkpoints: 5, connections: 5, isolatedCheckpoints: 0, unknownModeConnections: 0, connectionsWithEvidence: 4, floors: 2 });
    expect(graph.edges.find((e) => e.connectionId === conn.door)).toMatchObject({ lengthM: 4, lengthMethod: 'tape_measure' });
    const seen = expectContract(ConnectionEvidenceList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/connections/${conn.door}/evidence`, headers: bearer(viewer) })).json());
    expect(seen.items.map((i) => i.publicationState)).toEqual(['published']);

    // A later change to the live checkpoints does not alter the published snapshot.
    await inject({ method: 'POST', url: `/v1/places/${placeId}/checkpoints`, headers: bearer(contributor), payload: { type: 'room', name: 'Store', floorLevelIndex: 0 } });
    const again = expectContract(IndoorGraph, (await inject({ method: 'GET', url: `/v1/places/${placeId}/graph`, headers: bearer(viewer) })).json());
    expect(again.nodes).toHaveLength(5);

    const v2 = expectContract(GraphVersionSummary, (await inject({ method: 'POST', url: `/v1/places/${placeId}/graph/publish`, headers: bearer(contributor), payload: {} })).json());
    expect(v2).toMatchObject({ version: 2, nodeCount: 6 });
    const v3 = expectContract(GraphVersionSummary, (await inject({ method: 'POST', url: `/v1/places/${placeId}/graph/publish`, headers: bearer(contributor), payload: { restoreVersion: 1 } })).json());
    expect(v3).toMatchObject({ version: 3, nodeCount: 5, restoredFrom: 1 });
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/graph/publish`, headers: bearer(contributor), payload: { restoreVersion: 99 } }), 404, 'not_found');
    const list = expectContract(GraphVersionList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/graph/versions`, headers: bearer(viewer) })).json());
    expect(list.items.map((i) => i.version)).toEqual([3, 2, 1]);
  });

  it('routes a step-free profile through the elevator and a profile without needs down the stairs', async () => {
    const wc = expectContract(RouteResponse, (await route(viewer, wheelchair())).json());
    expect(wc.status).toBe('verified_route');
    expect(path(wc)).toEqual([cp.entrance, cp.hall, cp.lift0, cp.lift1, cp.room]);
    expect(wc.graphVersion).toBe(3);
    expect(wc.route!.floorChanges).toBe(1);
    expect(wc.route!.lengthM).toBeNull(); // not every connection has a recorded length
    expect(wc.checkpoints.map((c) => c.checkpointId).sort()).toEqual([cp.entrance, cp.hall, cp.lift0, cp.lift1, cp.room].sort());
    const reasons = wc.route!.steps.flatMap((s) => s.assessments.map((a) => a.reason));
    expect(reasons).toContain('ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED');
    expect(reasons).not.toContain('WIDTH_BELOW_MINIMUM'); // the visual estimate of 60 cm is ignored

    const none = expectContract(RouteResponse, (await route(viewer, custom())).json());
    expect(path(none)).toEqual([cp.entrance, cp.hall, cp.room]);
    expect(none.route!.steps[2]!.via?.mode).toBe('stairs');
  });

  it('rejects checkpoints that are not in the published graph and wrong catalog versions', async () => {
    const store = (await pool.query<{ id: string }>(`SELECT id FROM checkpoints WHERE place_id = $1 AND name = 'Store'`, [placeId])).rows[0]!.id;
    const res = await inject({ method: 'POST', url: `/v1/places/${placeId}/routes`, headers: bearer(viewer), payload: { fromCheckpointId: cp.entrance, toCheckpointId: store, profile: custom() } });
    expectProblem(res, 400, 'validation_failed');
    expectProblem(await route(viewer, { ...custom(), catalogVersion: '1999.1-1' }), 400, 'validation_failed');
  });

  it('a report from one client changes another client\'s route; confirmation, duplicates, notes and resolution', async () => {
    const create = await inject({ method: 'POST', url: `/v1/places/${placeId}/reports`, headers: bearer(other), payload: { connectionId: conn.lift, category: 'elevator_out_of_service', note: 'Sign on the door says out of order', isTest: true } });
    expect(create.statusCode).toBe(201);
    const created = expectContract(CreateReportResponse, create.json());
    expect(created).toMatchObject({ duplicate: false, report: { state: 'reported', isTest: true, reportedByMe: true, note: 'Sign on the door says out of order' } });

    // Unconfirmed: the viewer's route is no longer verified, but not closed either.
    const pending = expectContract(RouteResponse, (await route(viewer, wheelchair())).json());
    expect(pending.status).toBe('route_with_unknowns');
    expect(pending.route!.steps.flatMap((s) => s.assessments.map((a) => a.reason))).toContain('REPORT_UNCONFIRMED');

    // Viewer sees the report without the free-text note; a second report corroborates.
    const list = expectContract(ReportList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/reports`, headers: bearer(viewer) })).json());
    expect(list.items).toHaveLength(1);
    expect(list.items[0]).toMatchObject({ note: null, reportedByMe: false });
    expect(list.revision).toBe(pending.reportsRevision);
    const dup = expectContract(CreateReportResponse, (await inject({ method: 'POST', url: `/v1/places/${placeId}/reports`, headers: bearer(viewer), payload: { connectionId: conn.lift, category: 'elevator_out_of_service', isTest: true } })).json());
    expect(dup).toMatchObject({ duplicate: true, report: { id: created.report.id, corroborations: 1 } });

    // Only contributors review; a confirmed outage removes the only step-free route.
    expectProblem(await inject({ method: 'POST', url: `/v1/reports/${created.report.id}/review`, headers: bearer(viewer), payload: { action: 'confirm' } }), 403, 'forbidden');
    const confirmed = expectContract(BarrierReport, (await inject({ method: 'POST', url: `/v1/reports/${created.report.id}/review`, headers: bearer(contributor), payload: { action: 'confirm' } })).json());
    expect(confirmed.state).toBe('confirmed');
    const blocked = expectContract(RouteResponse, (await route(viewer, wheelchair())).json());
    expect(blocked.status).toBe('no_compatible_route');
    expect(blocked.route).toBeNull();
    expect(blocked.blockers.map((b) => b.reason)).toContain('STAIRS_NOT_STEP_FREE');
    expect(blocked.reportsRevision).not.toBe(pending.reportsRevision);

    // Overdue → stale (not resolved) → the route is unverified again, never "clear".
    await pool.query(`UPDATE barrier_reports SET recheck_after = now() - interval '1 minute' WHERE id = $1`, [created.report.id]);
    const stale = expectContract(RouteResponse, (await route(viewer, wheelchair())).json());
    expect(stale.status).toBe('route_with_unknowns');
    expect(stale.route!.steps.flatMap((s) => s.assessments.map((a) => a.reason))).toContain('REPORT_STALE');

    // Resolved: the verified route returns; a closed report cannot be reviewed again.
    await inject({ method: 'POST', url: `/v1/reports/${created.report.id}/review`, headers: bearer(contributor), payload: { action: 'resolve' } });
    expect(expectContract(RouteResponse, (await route(viewer, wheelchair())).json()).status).toBe('verified_route');
    expectProblem(await inject({ method: 'POST', url: `/v1/reports/${created.report.id}/review`, headers: bearer(contributor), payload: { action: 'reject' } }), 409, 'stale_state');
    const closed = expectContract(ReportList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/reports?includeClosed=true`, headers: bearer(viewer) })).json());
    expect(closed.items[0]).toMatchObject({ state: 'resolved' });
    expect(expectContract(ReportList, (await inject({ method: 'GET', url: `/v1/places/${placeId}/reports`, headers: bearer(viewer) })).json()).items).toEqual([]);
  });

  it('validates report targets', async () => {
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/reports`, headers: bearer(viewer), payload: { category: 'blocked_path' } }), 400, 'validation_failed');
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/reports`, headers: bearer(viewer), payload: { category: 'blocked_path', checkpointId: cp.hall, connectionId: conn.door } }), 400, 'validation_failed');
    expectProblem(await inject({ method: 'POST', url: `/v1/places/${placeId}/reports`, headers: bearer(viewer), payload: { category: 'blocked_path', checkpointId: uuidv7() } }), 404, 'not_found');
    expectProblem(await inject({ method: 'GET', url: `/v1/places/${placeId}/reports` }), 401, 'unauthorized');
  });

  it('keeps connection evidence out of place-level facts', async () => {
    const detail = (await inject({ method: 'GET', url: `/v1/places/${placeId}`, headers: bearer(viewer) })).json();
    expect((detail.facts ?? []).filter((f: { key: string }) => f.key === 'door.clear_width_cm' || f.key === 'passage.clear_width_cm')).toEqual([]);
  });
});
