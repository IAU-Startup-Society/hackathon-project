/**
 * AccessGraph publication, AccessPath routing, connection evidence and temporary barrier reports
 * (docs/indoor-platform/04, 06). Routing is deterministic (engine `planRoute`); viewing graphs and
 * planning routes never calls an AI provider. Profiles are request bodies only (ADR-014): this
 * service never logs, stores or forwards them.
 */
import { Injectable } from '@nestjs/common';
import {
  type AddConnectionEvidenceRequest,
  type BarrierReport,
  type ConnectionEvidence,
  type ConnectionEvidenceList,
  type CreateReportRequest,
  type CreateReportResponse,
  type GraphVersionList,
  type GraphVersionSummary,
  type IndoorGraph,
  type Measurement,
  MEASUREMENT_QUANTITIES_BY_FEATURE,
  MEASUREMENT_UNITS_BY_QUANTITY,
  OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
  type PlanRouteRequest,
  type PublishGraphRequest,
  REPORT_RECHECK_HOURS,
  RESULT_ELIGIBLE_MEASUREMENT_METHODS,
  type ReportCategory,
  type ReportList,
  type ReportState,
  type ReviewReportRequest,
  type RouteCheckpointRef,
  type RouteResponse,
} from '@accesslens/contracts';
import { CATALOG_VERSION, edgeBucket, planRoute, type RouteReportInput } from '@accesslens/engine';
import type { AuthUser } from '../auth/auth-user.js';
import { CONTRIBUTOR_ROLES, requireContributor } from '../checkpoints/contributor.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { type PlaceRow, PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';
import { toEngineProfile } from '../suitability/profile.js';
import { type EvidenceRow, type GraphVersionRow, IndoorRepository, type MeasurementRow, type ReportRow } from './indoor.repository.js';

const isContributor = (u: AuthUser) => CONTRIBUTOR_ROLES.includes(u.role);

export function effectiveReportState(r: Pick<ReportRow, 'state' | 'recheck_after'>, asOf: Date): ReportState {
  if ((r.state === 'reported' || r.state === 'confirmed') && r.recheck_after.getTime() <= asOf.getTime()) return 'stale';
  return r.state as ReportState;
}

function toSummary(r: GraphVersionRow): GraphVersionSummary {
  return {
    graphVersionId: r.id,
    placeId: r.place_id,
    version: r.version,
    publishedAt: r.published_at.toISOString(),
    nodeCount: r.node_count,
    edgeCount: r.edge_count,
    restoredFrom: r.restored_from,
    note: r.note,
  };
}

function toMeasurement(m: MeasurementRow): Measurement {
  return {
    id: m.id,
    observationId: m.observation_id,
    quantity: m.quantity as Measurement['quantity'],
    value: Number(m.value),
    unit: m.unit as Measurement['unit'],
    method: m.method as Measurement['method'],
    uncertainty: m.uncertainty === null ? null : Number(m.uncertainty),
    measuredAt: m.measured_at.toISOString(),
    usedForResults: (RESULT_ELIGIBLE_MEASUREMENT_METHODS as readonly string[]).includes(m.method),
  };
}

function toEvidence(o: EvidenceRow, ms: MeasurementRow[]): ConnectionEvidence {
  return {
    observationId: o.id,
    connectionId: o.connection_id,
    featureType: o.feature_type as ConnectionEvidence['featureType'],
    attributes: o.attributes,
    publicationState: o.visibility === 'published' ? 'published' : 'private',
    observedAt: o.observed_at.toISOString(),
    measurements: ms.map(toMeasurement),
  };
}

@Injectable()
export class IndoorService {
  constructor(
    private readonly repo: IndoorRepository,
    private readonly placesRepo: PlacesRepository,
    private readonly places: PlacesService,
  ) {}

  private async visiblePlace(placeId: string): Promise<PlaceRow> {
    const place = await this.placesRepo.findById(placeId, this.places.includeFixtures);
    if (!place) throw new ProblemException('not_found', 'No such place.');
    return place;
  }

  private async publishedGraph(placeId: string): Promise<GraphVersionRow> {
    const v = await this.repo.latestVersion(placeId);
    if (!v) throw new ProblemException('not_found', 'This place has no published indoor graph yet.');
    return v;
  }

  // ── Graph ──────────────────────────────────────────────────────────────────

  async graph(placeId: string): Promise<IndoorGraph> {
    const place = await this.visiblePlace(placeId);
    const v = await this.publishedGraph(placeId);
    const { nodes, edges } = v.snapshot;
    const linked = new Set(edges.flatMap((e) => [e.fromCheckpointId, e.toCheckpointId]));
    const withEvidence = await this.repo.connectionsWithEvidence(placeId, edges.map((e) => e.connectionId));
    return {
      placeId,
      graphVersionId: v.id,
      version: v.version,
      publishedAt: v.published_at.toISOString(),
      note: v.note,
      geometry: 'schematic',
      nodes,
      edges,
      coverage: {
        checkpoints: nodes.length,
        connections: edges.length,
        isolatedCheckpoints: nodes.filter((n) => !linked.has(n.checkpointId)).length,
        unknownModeConnections: edges.filter((e) => e.mode === 'unknown').length,
        connectionsWithEvidence: edges.filter((e) => withEvidence.has(e.connectionId)).length,
        floors: new Set(nodes.map((n) => n.floorId).filter((f) => f !== null)).size,
      },
      isFixture: place.is_fixture,
    };
  }

  async versions(placeId: string): Promise<GraphVersionList> {
    await this.visiblePlace(placeId);
    return { items: (await this.repo.versions(placeId)).map(toSummary) };
  }

  async publish(user: AuthUser, placeId: string, body: PublishGraphRequest): Promise<GraphVersionSummary> {
    requireContributor(user);
    const place = await this.visiblePlace(placeId);
    if (place.status !== 'active') throw new ProblemException('conflict', 'The place is not active.');
    const res = await this.repo.publish({
      placeId,
      isFixture: place.is_fixture,
      note: body.note ?? null,
      restoreVersion: body.restoreVersion ?? null,
      userId: user.id,
    });
    if (!res) {
      throw body.restoreVersion !== undefined
        ? new ProblemException('not_found', `Version ${body.restoreVersion} does not exist for this place.`)
        : new ProblemException('conflict', 'The place has no active checkpoints to publish.');
    }
    return toSummary(res.row);
  }

  // ── Routes ─────────────────────────────────────────────────────────────────

  async route(placeId: string, body: PlanRouteRequest): Promise<RouteResponse> {
    const profile = toEngineProfile(body.profile, '/body/profile');
    const asOf = body.asOf ?? new Date().toISOString();
    const place = await this.visiblePlace(placeId);
    const v = await this.publishedGraph(placeId);
    const { nodes, edges } = v.snapshot;
    const known = new Set(nodes.map((n) => n.checkpointId));
    const issues = [
      ...(known.has(body.fromCheckpointId) ? [] : [{ pointer: '/body/fromCheckpointId', message: 'not a checkpoint of the published graph' }]),
      ...(known.has(body.toCheckpointId) ? [] : [{ pointer: '/body/toCheckpointId', message: 'not a checkpoint of the published graph' }]),
    ];
    if (issues.length) throw new ValidationProblemException(issues);

    const include = this.places.includeFixtures;
    const [observations, reportRows, revision, stops] = await Promise.all([
      this.repo.routeObservations(placeId, include, edgeBucket),
      this.repo.reportsOf(placeId, false),
      this.repo.reportsRevision(placeId),
      this.repo.tourStops(placeId, include),
    ]);
    const asOfDate = new Date(asOf);
    const reports: RouteReportInput[] = reportRows.map((r) => ({
      id: r.id,
      checkpointId: r.checkpoint_id,
      connectionId: r.connection_id,
      category: r.category,
      state: effectiveReportState(r, asOfDate) as RouteReportInput['state'],
    }));
    const result = planRoute(
      {
        nodes: nodes.map((n) => ({ id: n.checkpointId, type: n.type, name: n.name, floorId: n.floorId, floorLevel: n.floorLevel })),
        edges: edges.map((e) => ({ id: e.connectionId, fromId: e.fromCheckpointId, toId: e.toCheckpointId, mode: e.mode, bidirectional: e.isBidirectional, lengthM: e.lengthM })),
        observations,
        reports,
      },
      { fromId: body.fromCheckpointId, toId: body.toCheckpointId, profile, asOf },
    );

    const mentioned = new Set<string>([body.fromCheckpointId, body.toCheckpointId]);
    for (const plan of [result.route, result.alternative]) for (const s of plan?.steps ?? []) mentioned.add(s.checkpointId);
    for (const id of result.blockedPath ?? []) mentioned.add(id);
    const byId = new Map(nodes.map((n) => [n.checkpointId, n]));
    const checkpoints: RouteCheckpointRef[] = [...mentioned].sort().map((id) => {
      const n = byId.get(id)!;
      return { checkpointId: id, name: n.name, type: n.type, floorLevel: n.floorLevel, floorLabel: n.floorLabel, tourStop: stops.get(id) ?? null };
    });

    return {
      placeId,
      isFixture: place.is_fixture,
      graphVersionId: v.id,
      graphVersion: v.version,
      reportsRevision: revision,
      ...(result as unknown as Pick<RouteResponse, 'status' | 'route' | 'alternative' | 'blockers' | 'blockedPath' | 'constraints' | 'routeEngineVersion'>),
      checkpoints,
      catalogVersion: CATALOG_VERSION,
      asOf: asOfDate.toISOString(),
    };
  }

  // ── Connection evidence ────────────────────────────────────────────────────

  async addEvidence(user: AuthUser, placeId: string, connectionId: string, body: AddConnectionEvidenceRequest): Promise<ConnectionEvidence> {
    requireContributor(user);
    const place = await this.visiblePlace(placeId);
    if (place.status !== 'active') throw new ProblemException('conflict', 'The place is not active.');
    if (!(await this.repo.connectionOfPlace(placeId, connectionId))) throw new ProblemException('not_found', 'No such connection in this place.');
    const m = body.measurement;
    if (m) {
      const allowed = MEASUREMENT_QUANTITIES_BY_FEATURE[body.featureType] ?? [];
      if (!(allowed as readonly string[]).includes(m.quantity)) {
        throw new ValidationProblemException([{ pointer: '/body/measurement/quantity', message: `not measurable on ${body.featureType}` }]);
      }
      if (!(MEASUREMENT_UNITS_BY_QUANTITY[m.quantity] as readonly string[]).includes(m.unit)) {
        throw new ValidationProblemException([{ pointer: '/body/measurement/unit', message: `unit not valid for ${m.quantity}` }]);
      }
      if (m.measuredAt && new Date(m.measuredAt).getTime() > Date.now() + 5 * 60_000) {
        throw new ValidationProblemException([{ pointer: '/body/measurement/measuredAt', message: 'in the future' }]);
      }
    }
    const observedAt = body.observedAt ? new Date(body.observedAt) : new Date();
    if (observedAt.getTime() > Date.now() + 5 * 60_000) throw new ValidationProblemException([{ pointer: '/body/observedAt', message: 'in the future' }]);
    const attributes = Object.fromEntries(Object.entries(body.attributes ?? {}).filter(([, v]) => v !== null && v !== undefined));
    const { observation, measurements } = await this.repo.insertEvidence({
      placeId,
      connectionId,
      featureType: body.featureType,
      attributes,
      attributesSchemaVersion: OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
      temporalClass: body.featureType === 'obstruction' ? 'temporary' : 'structural',
      observedAt,
      userId: user.id,
      isFixture: place.is_fixture,
      measurement: m
        ? { quantity: m.quantity, value: m.value, unit: m.unit, method: m.method, uncertainty: m.uncertainty ?? null, measuredAt: m.measuredAt ? new Date(m.measuredAt) : new Date(), deviceModel: m.deviceModel ?? null, note: m.note ?? null }
        : null,
    });
    return toEvidence(observation, measurements);
  }

  async listEvidence(user: AuthUser, placeId: string, connectionId: string): Promise<ConnectionEvidenceList> {
    await this.visiblePlace(placeId);
    if (!(await this.repo.connectionOfPlace(placeId, connectionId))) throw new ProblemException('not_found', 'No such connection in this place.');
    const { observations, measurements } = await this.repo.evidenceOf(placeId, connectionId, isContributor(user));
    return { items: observations.map((o) => toEvidence(o, measurements.get(o.id) ?? [])) };
  }

  // ── Reports ────────────────────────────────────────────────────────────────

  private toReport(r: ReportRow, user: AuthUser, asOf: Date): BarrierReport {
    const mine = r.reported_by === user.id;
    return {
      id: r.id,
      placeId: r.place_id,
      checkpointId: r.checkpoint_id,
      connectionId: r.connection_id,
      category: r.category as ReportCategory,
      state: effectiveReportState(r, asOf),
      isTest: r.is_test,
      // Free text may name people; only contributors and the reporter see it.
      note: mine || isContributor(user) ? r.note : null,
      reportedAt: r.created_at.toISOString(),
      confirmedAt: r.confirmed_at?.toISOString() ?? null,
      resolvedAt: r.resolved_at?.toISOString() ?? null,
      recheckAfter: r.recheck_after.toISOString(),
      updatedAt: r.updated_at.toISOString(),
      corroborations: r.corroborations,
      reportedByMe: mine,
    };
  }

  async listReports(user: AuthUser, placeId: string, includeClosed: boolean): Promise<ReportList> {
    await this.visiblePlace(placeId);
    const now = new Date();
    const [rows, revision] = await Promise.all([this.repo.reportsOf(placeId, includeClosed), this.repo.reportsRevision(placeId)]);
    return { items: rows.map((r) => this.toReport(r, user, now)), revision, asOf: now.toISOString() };
  }

  async createReport(user: AuthUser, placeId: string, body: CreateReportRequest): Promise<CreateReportResponse> {
    const place = await this.visiblePlace(placeId);
    if (place.status !== 'active') throw new ProblemException('conflict', 'The place is not active.');
    if ((body.checkpointId === undefined) === (body.connectionId === undefined)) {
      throw new ValidationProblemException([{ pointer: '/body/checkpointId', message: 'give exactly one of checkpointId or connectionId' }]);
    }
    if (body.checkpointId && !(await this.repo.checkpointOfPlace(placeId, body.checkpointId))) {
      throw new ProblemException('not_found', 'No such active checkpoint in this place.');
    }
    if (body.connectionId && !(await this.repo.connectionOfPlace(placeId, body.connectionId))) {
      throw new ProblemException('not_found', 'No such connection in this place.');
    }
    const { row, duplicate } = await this.repo.createOrCorroborate({
      placeId,
      checkpointId: body.checkpointId ?? null,
      connectionId: body.connectionId ?? null,
      category: body.category,
      note: body.note ?? null,
      isTest: body.isTest ?? false,
      userId: user.id,
      recheckHours: REPORT_RECHECK_HOURS[body.category],
    });
    return { report: this.toReport(row, user, new Date()), duplicate };
  }

  async reviewReport(user: AuthUser, reportId: string, body: ReviewReportRequest): Promise<BarrierReport> {
    requireContributor(user);
    const existing = await this.repo.findReport(reportId);
    if (!existing || !(await this.placesRepo.findById(existing.place_id, this.places.includeFixtures))) {
      throw new ProblemException('not_found', 'No such report.');
    }
    const row = await this.repo.review(reportId, body.action, user.id, REPORT_RECHECK_HOURS[existing.category as ReportCategory]);
    if (!row) throw new ProblemException('stale_state', 'The report is already closed.');
    return this.toReport(row, user, new Date());
  }
}
