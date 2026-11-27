import { Body, Controller, Get, HttpCode, Param, Post, Query } from '@nestjs/common';
import {
  AddConnectionEvidenceRequest,
  type BarrierReport,
  type ConnectionEvidence,
  type ConnectionEvidenceList,
  ConnectionIdParams,
  CreateReportRequest,
  type CreateReportResponse,
  type GraphVersionList,
  type GraphVersionSummary,
  type IndoorGraph,
  ListReportsQuery,
  PlaceIdParams,
  PlanRouteRequest,
  PublishGraphRequest,
  ReportIdParams,
  type ReportList,
  ReviewReportRequest,
  type RouteResponse,
} from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { IndoorService } from './indoor.service.js';

/** Indoor spatial platform — graph, routes, connection evidence, reports (docs/indoor-platform/04). */
@Controller()
export class IndoorController {
  constructor(private readonly indoor: IndoorService) {}

  /** getPlaceGraph */
  @Get('places/:placeId/graph')
  graph(@Param({ schema: PlaceIdParams }) p: PlaceIdParams): Promise<IndoorGraph> {
    return this.indoor.graph(p.placeId);
  }

  /** listGraphVersions */
  @Get('places/:placeId/graph/versions')
  versions(@Param({ schema: PlaceIdParams }) p: PlaceIdParams): Promise<GraphVersionList> {
    return this.indoor.versions(p.placeId);
  }

  /** publishGraph — 201 */
  @Post('places/:placeId/graph/publish')
  @HttpCode(201)
  publish(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) p: PlaceIdParams,
    @Body({ schema: PublishGraphRequest }) body: PublishGraphRequest,
  ): Promise<GraphVersionSummary> {
    return this.indoor.publish(user, p.placeId, body);
  }

  /** planRoute — 200 (stateless; the profile is not stored or logged) */
  @Post('places/:placeId/routes')
  @HttpCode(200)
  route(@Param({ schema: PlaceIdParams }) p: PlaceIdParams, @Body({ schema: PlanRouteRequest }) body: PlanRouteRequest): Promise<RouteResponse> {
    return this.indoor.route(p.placeId, body);
  }

  /** listConnectionEvidence */
  @Get('places/:placeId/connections/:connectionId/evidence')
  listEvidence(@CurrentUser() user: AuthUser, @Param({ schema: ConnectionIdParams }) p: ConnectionIdParams): Promise<ConnectionEvidenceList> {
    return this.indoor.listEvidence(user, p.placeId, p.connectionId);
  }

  /** addConnectionEvidence — 201 */
  @Post('places/:placeId/connections/:connectionId/evidence')
  @HttpCode(201)
  addEvidence(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ConnectionIdParams }) p: ConnectionIdParams,
    @Body({ schema: AddConnectionEvidenceRequest }) body: AddConnectionEvidenceRequest,
  ): Promise<ConnectionEvidence> {
    return this.indoor.addEvidence(user, p.placeId, p.connectionId, body);
  }

  /** listPlaceReports */
  @Get('places/:placeId/reports')
  reports(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) p: PlaceIdParams,
    @Query({ schema: ListReportsQuery }) q: ListReportsQuery,
  ): Promise<ReportList> {
    return this.indoor.listReports(user, p.placeId, q.includeClosed === 'true');
  }

  /** createPlaceReport — 201 */
  @Post('places/:placeId/reports')
  @HttpCode(201)
  createReport(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) p: PlaceIdParams,
    @Body({ schema: CreateReportRequest }) body: CreateReportRequest,
  ): Promise<CreateReportResponse> {
    return this.indoor.createReport(user, p.placeId, body);
  }

  /** reviewReport */
  @Post('reports/:reportId/review')
  @HttpCode(200)
  reviewReport(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ReportIdParams }) p: ReportIdParams,
    @Body({ schema: ReviewReportRequest }) body: ReviewReportRequest,
  ): Promise<BarrierReport> {
    return this.indoor.reviewReport(user, p.reportId, body);
  }
}
