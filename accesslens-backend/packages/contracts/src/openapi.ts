/**
 * Builds the OpenAPI 3.0.3 document for contract v0 from the zod schemas.
 * Not exported from the package root, so the API runtime does not load the generator.
 */
import { OpenAPIRegistry, OpenApiGeneratorV3, type ResponseConfig, type RouteConfig } from '@asteasolutions/zod-to-openapi';
import { z } from 'zod';
import * as analysis from './analysis.js';
import * as auth from './auth.js';
import { PROBLEM_CONTENT_TYPE, ProblemDetails } from './common.js';
import * as health from './health.js';
import * as observations from './observations.js';
import * as places from './places.js';
import * as capture from './capture.js';
import * as tours from './tours.js';
import * as catalog from './catalog.js';
import * as suitability from './suitability.js';
import * as reviews from './reviews.js';
import * as facts from './facts.js';
import * as chain from './chain.js';
import * as live from './live.js';
import * as indoor from './indoor.js';
import { ROUTES, type OperationId } from './routes.js';

export const CONTRACT_VERSION = '0.1.0';

export type OpenApiDocument = ReturnType<OpenApiGeneratorV3['generateDocument']>;

export function buildOpenApiDocument(): OpenApiDocument {
  const r = new OpenAPIRegistry();

  r.registerComponent('securitySchemes', 'bearerAuth', {
    type: 'http',
    scheme: 'bearer',
    bearerFormat: 'JWT',
    description: 'Access token from createGuestSession/refreshSession. The Swift generator ignores securitySchemes; add it with a client middleware.',
  });

  // Component schemas come from `.meta({ id })` on each zod schema (zod 4 native metadata).

  const json = <T extends import('zod').ZodType>(schema: T, description: string): ResponseConfig => ({
    description,
    content: { 'application/json': { schema } },
  });
  const problem = (description: string): ResponseConfig => ({
    description,
    content: { [PROBLEM_CONTENT_TYPE]: { schema: ProblemDetails } },
  });
  const errors = (...codes: Array<'400' | '401' | '403' | '404' | '409' | '413' | '415' | '429' | '502' | '503' | '504'>) => {
    const text: Record<string, string> = {
      '400': 'validation_failed',
      '401': 'unauthorized — refresh the access token once, then start a new guest session',
      '403': 'forbidden',
      '404': 'not_found (or not visible to the caller)',
      '409': 'conflict / stale_state / analysis_in_progress',
      '413': 'payload_too_large',
      '415': 'unsupported_media_type',
      '429': 'rate_limited (see Retry-After)',
      '502': 'analysis_invalid_output (retryable)',
      '503': 'analysis_provider_unavailable (retryable) / analysis_budget_exceeded',
      '504': 'analysis_timeout (retryable)',
    };
    const out: Record<string, ResponseConfig> = {};
    for (const c of codes) out[c] = problem(text[c]!);
    out.default = problem('Unexpected error (internal_error)');
    return out;
  };

  const route = (operationId: OperationId, cfg: Omit<RouteConfig, 'method' | 'path' | 'operationId'>) => {
    const def = ROUTES[operationId];
    r.registerPath({
      ...cfg,
      operationId,
      method: def.method.toLowerCase() as 'get' | 'post' | 'patch' | 'put' | 'delete',
      path: def.path,
      ...(def.auth === 'none' ? { security: [] } : {}),
    });
  };

  route('getHealth', {
    tags: ['health'],
    summary: 'Liveness',
    responses: { '200': json(health.HealthResponse, 'The process is up') },
  });
  route('getReadiness', {
    tags: ['health'],
    summary: 'Readiness of database, storage and AI-provider configuration (no secret values)',
    responses: {
      '200': json(health.ReadinessResponse, 'Ready'),
      '503': json(health.ReadinessResponse, 'Not ready; `checks` says which dependency failed'),
    },
  });
  route('createGuestSession', {
    tags: ['auth'],
    summary: 'Start a guest session',
    request: { body: { required: false, content: { 'application/json': { schema: auth.CreateGuestSessionRequest } } } },
    responses: { '201': json(auth.GuestSession, 'Guest session created'), ...errors('400', '429') },
  });
  route('refreshSession', {
    tags: ['auth'],
    summary: 'Rotate tokens. Reusing an already-rotated refresh token revokes the whole session chain (401).',
    request: { body: { required: true, content: { 'application/json': { schema: auth.RefreshSessionRequest } } } },
    responses: { '200': json(auth.TokenPair, 'New token pair'), ...errors('400', '401', '429') },
  });
  route('redeemInvite', {
    tags: ['auth'],
    summary: 'Redeem an invite code to become a contributor and set a pseudonymous handle',
    request: { body: { required: true, content: { 'application/json': { schema: auth.RedeemInviteRequest } } } },
    responses: {
      '200': json(auth.RedeemInviteResponse, 'Upgraded user'),
      ...errors('400', '401', '404', '409', '429'),
    },
  });
  route('getMe', {
    tags: ['auth'],
    summary: 'Current user',
    responses: { '200': json(auth.User, 'Current user'), ...errors('401', '429') },
  });
  route('listPlaces', {
    tags: ['places'],
    summary: 'Places in a map viewport (no personalisation). bbox is minLon,minLat,maxLon,maxLat — longitude first.',
    request: { query: places.ListPlacesQuery },
    responses: { '200': json(places.PlaceList, 'Places in the box'), ...errors('400', '401', '429') },
  });
  route('getPlace', {
    tags: ['places'],
    summary: 'Place detail (v0: place, floors, checkpoints; evidence is added in Phase 02/03)',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(places.PlaceDetail, 'Place detail'), ...errors('400', '401', '404', '429') },
  });
  route('createScan', {
    tags: ['analysis'],
    summary: 'Open a capture scan',
    request: { body: { required: true, content: { 'application/json': { schema: analysis.CreateScanRequest } } } },
    responses: { '201': json(analysis.ScanCreated, 'Scan created'), ...errors('400', '401', '404', '429') },
  });
  route('analyzeFrame', {
    tags: ['analysis'],
    summary: 'Synchronous keyframe analysis (multipart: `image` JPEG ≤ 1.5 MB, ≤ 2048 px long edge; `meta` JSON)',
    request: {
      params: analysis.ScanIdParams,
      body: {
        required: true,
        content: {
          'multipart/form-data': {
            schema: z.object({
              [analysis.FRAME_IMAGE_PART]: z.string().meta({ format: 'binary', description: 'Upright JPEG, metadata stripped' }),
              [analysis.FRAME_META_PART]: analysis.FrameMeta,
            }),
            encoding: {
              [analysis.FRAME_IMAGE_PART]: { contentType: 'image/jpeg' },
              [analysis.FRAME_META_PART]: { contentType: 'application/json' },
            },
          },
        },
      },
    },
    responses: {
      '200': json(analysis.KeyframeAnalysisResponse, 'Analysis result (suggestions are private until a person confirms them)'),
      ...errors('400', '401', '404', '409', '413', '415', '429', '502', '503', '504'),
    },
  });

  // ── Phase 04: capture (07 §4.3, §4.5) ──────────────────────────────────────
  const body = <T extends import('zod').ZodType>(schema: T) => ({
    body: { required: true, content: { 'application/json': { schema } } },
  });
  route('createPlace', {
    tags: ['capture'],
    summary: 'Create a place (contributor). 409 possible_duplicate lists `candidates` within 75 m unless confirmNotDuplicate.',
    request: body(capture.CreatePlaceRequest),
    responses: { '201': json(places.PlaceDetail, 'Place created'), ...errors('400', '401', '403', '409', '429') },
  });
  route('listCheckpoints', {
    tags: ['capture'],
    summary: 'Active checkpoints of a place',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(capture.CheckpointList, 'Checkpoints'), ...errors('400', '401', '404', '429') },
  });
  route('createCheckpoint', {
    tags: ['capture'],
    summary: 'Create a checkpoint (contributor); creates the floor if needed',
    request: { params: places.PlaceIdParams, ...body(capture.CreateCheckpointRequest) },
    responses: { '201': json(places.Checkpoint, 'Checkpoint created'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('listConnections', {
    tags: ['capture'],
    summary: 'Checkpoint connections of a place (a connection is not evidence that it is usable)',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(capture.CheckpointConnectionList, 'Connections'), ...errors('400', '401', '404', '429') },
  });
  route('createConnection', {
    tags: ['capture'],
    summary: 'Connect two checkpoints of the same place (contributor)',
    request: { params: places.PlaceIdParams, ...body(capture.CreateConnectionRequest) },
    responses: { '201': json(capture.CheckpointConnection, 'Connection created'), ...errors('400', '401', '403', '404', '409', '429') },
  });

  route('getPlaceChain', {
    tags: ['capture'],
    summary: 'Checkpoints in breadth-first order from the entrance over connections, with each one\'s general facts. Links only record how spots are connected, not whether a route is usable.',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(chain.CheckpointChain, 'Chain'), ...errors('400', '401', '404', '429') },
  });

  // ── Indoor spatial platform (docs/indoor-platform/04) ──────────────────────
  route('getPlaceGraph', {
    tags: ['indoor'],
    summary: 'Newest published graph version of a place (schematic: no venue coordinates). 404 when none is published.',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(indoor.IndoorGraph, 'Published graph'), ...errors('400', '401', '404', '429') },
  });
  route('listGraphVersions', {
    tags: ['indoor'],
    summary: 'Published graph versions, newest first.',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(indoor.GraphVersionList, 'Versions'), ...errors('400', '401', '404', '429') },
  });
  route('publishGraph', {
    tags: ['indoor'],
    summary: 'Contributor: snapshot the current checkpoints and connections as a new immutable version (or restore an earlier one) and publish pending connection evidence, in one transaction.',
    request: { params: places.PlaceIdParams, ...body(indoor.PublishGraphRequest) },
    responses: { '201': json(indoor.GraphVersionSummary, 'Published'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('planRoute', {
    tags: ['indoor'],
    summary: 'Deterministic profile-aware route over the newest published graph, current published evidence and current reports. Unknown conditions are never treated as passable. The profile is not stored or logged.',
    request: { params: places.PlaceIdParams, ...body(indoor.PlanRouteRequest) },
    responses: { '200': json(indoor.RouteResponse, 'Route assessment'), ...errors('400', '401', '404', '409', '429') },
  });
  route('listConnectionEvidence', {
    tags: ['indoor'],
    summary: 'Evidence recorded on a connection (published; contributors also see drafts).',
    request: { params: indoor.ConnectionIdParams },
    responses: { '200': json(indoor.ConnectionEvidenceList, 'Evidence'), ...errors('400', '401', '404', '429') },
  });
  route('addConnectionEvidence', {
    tags: ['indoor'],
    summary: 'Contributor: record a human-confirmed observation (and optional measurement) on a connection. Stays private until the next graph publication.',
    request: { params: indoor.ConnectionIdParams, ...body(indoor.AddConnectionEvidenceRequest) },
    responses: { '201': json(indoor.ConnectionEvidence, 'Recorded'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('listPlaceReports', {
    tags: ['indoor'],
    summary: 'Current temporary barrier reports of a place (open, stale; optionally recently closed). Poll and compare `revision`.',
    request: { params: places.PlaceIdParams, query: indoor.ListReportsQuery },
    responses: { '200': json(indoor.ReportList, 'Reports'), ...errors('400', '401', '404', '429') },
  });
  route('createPlaceReport', {
    tags: ['indoor'],
    summary: 'Report a temporary barrier on a checkpoint or connection. Unconfirmed until a contributor confirms it; an open report of the same kind on the same spot is corroborated instead.',
    request: { params: places.PlaceIdParams, ...body(indoor.CreateReportRequest) },
    responses: { '201': json(indoor.CreateReportResponse, 'Created or corroborated'), ...errors('400', '401', '404', '409', '429') },
  });
  route('reviewReport', {
    tags: ['indoor'],
    summary: 'Contributor: confirm, resolve or reject a report.',
    request: { params: indoor.ReportIdParams, ...body(indoor.ReviewReportRequest) },
    responses: { '200': json(indoor.BarrierReport, 'Updated report'), ...errors('400', '401', '403', '404', '409', '429') },
  });

  // ── Live 2.0: stateless live semantic analysis (docs/live-2/04) ─────────────
  route('analyzeLiveFrame', {
    tags: ['analysis'],
    summary: 'Stateless live-frame semantic analysis (multipart: `image` JPEG ≤ 400 kB, ≤ 1024 px; `meta` JSON). Nothing is stored; results are unverified hints for the camera overlay, never facts about a place.',
    request: {
      body: {
        required: true,
        content: {
          'multipart/form-data': {
            schema: z.object({
              [live.LIVE_IMAGE_PART]: z.string().meta({ format: 'binary', description: 'Upright JPEG, metadata stripped' }),
              [live.LIVE_META_PART]: live.LiveFrameMeta,
            }),
            encoding: {
              [live.LIVE_IMAGE_PART]: { contentType: 'image/jpeg' },
              [live.LIVE_META_PART]: { contentType: 'application/json' },
            },
          },
        },
      },
    },
    responses: {
      '200': json(live.LiveAnalysisResponse, 'Live observations (ephemeral, unverified)'),
      ...errors('400', '401', '409', '413', '415', '429', '502', '503', '504'),
    },
  });

  // ── Phase 04: tours (07 §4.9) ──────────────────────────────────────────────
  route('listPlaceTours', {
    tags: ['tours'],
    summary: 'Published tours of a place; show the label for each `kind` ("Photo walkthrough" / "360° tour")',
    request: { params: places.PlaceIdParams },
    responses: { '200': json(tours.TourList, 'Tours'), ...errors('400', '401', '404', '429') },
  });
  route('getTour', {
    tags: ['tours'],
    summary: 'Tour detail: nodes (media URL, projection, initial view, caption), links, hotspots with the published observation, per-node summary. Drafts: author only.',
    request: { params: tours.TourIdParams },
    responses: { '200': json(tours.TourDetail, 'Tour'), ...errors('400', '401', '404', '429') },
  });
  route('createTour', {
    tags: ['tours'],
    summary: 'Create a draft tour (contributor)',
    request: body(tours.CreateTourRequest),
    responses: { '201': json(tours.TourDetail, 'Draft tour'), ...errors('400', '401', '403', '404', '429') },
  });
  route('createTourNode', {
    tags: ['tours'],
    summary: 'Add a stop to a draft tour (author)',
    request: { params: tours.TourIdParams, ...body(tours.CreateTourNodeRequest) },
    responses: { '201': json(tours.TourItemCreated, 'Node created'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('createTourLink', {
    tags: ['tours'],
    summary: 'Add a directed link between two stops of a draft tour (the reverse link is its own row). Never traversability evidence.',
    request: { params: tours.TourIdParams, ...body(tours.CreateTourLinkRequest) },
    responses: { '201': json(tours.TourItemCreated, 'Link created'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('createTourHotspot', {
    tags: ['tours'],
    summary: 'Add a hotspot to a stop of a draft tour',
    request: { params: tours.TourIdParams, ...body(tours.CreateHotspotRequest) },
    responses: { '201': json(tours.TourItemCreated, 'Hotspot created'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('publishTour', {
    tags: ['tours'],
    summary: 'Publish a draft tour. 409 conflict when any hotspot points to an unpublished observation or media is not clean; `errors[]` lists each problem (TOUR_PUBLISH_PROBLEMS).',
    request: { params: tours.TourIdParams, ...body(tours.PublishTourRequest) },
    responses: { '200': json(tours.TourDetail, 'Published tour'), ...errors('400', '401', '403', '404', '409', '429') },
  });

  // ── Phase 02: scans, review, anchors, publish (additive) ──────────────────
  route('getScan', {
    tags: ['analysis'],
    summary: 'Scan with frames, analyses and draft observations (owner only; others get 404)',
    request: { params: analysis.ScanIdParams },
    responses: { '200': json(analysis.ScanDetail, 'Scan detail'), ...errors('400', '401', '404', '429') },
  });
  route('deleteScan', {
    tags: ['analysis'],
    summary: 'Delete a scan and its private data now (published observations and media stay)',
    request: { params: analysis.ScanIdParams },
    responses: { '204': { description: 'Deleted' }, ...errors('400', '401', '404', '429') },
  });
  route('createManualObservation', {
    tags: ['analysis'],
    summary: 'Add a feature manually to a scan (private, origin manual, review state confirmed)',
    request: {
      params: analysis.ScanIdParams,
      body: { required: true, content: { 'application/json': { schema: observations.CreateManualObservationRequest } } },
    },
    responses: { '201': json(observations.Observation, 'Manual observation'), ...errors('400', '401', '404', '429') },
  });
  route('publishScan', {
    tags: ['analysis'],
    summary: 'Publish confirmed/corrected observations (and chosen evidence images) of a scan — contributors only',
    request: {
      params: analysis.ScanIdParams,
      body: { required: true, content: { 'application/json': { schema: observations.PublishScanRequest } } },
    },
    responses: {
      '200': json(observations.PublishScanResponse, 'Published and skipped items'),
      ...errors('400', '401', '403', '404', '429'),
    },
  });
  route('reviewObservation', {
    tags: ['analysis'],
    summary: 'Confirm, correct or reject an unpublished observation (owner only)',
    request: {
      params: observations.ObservationIdParams,
      body: { required: true, content: { 'application/json': { schema: observations.ReviewObservationRequest } } },
    },
    responses: { '200': json(observations.Observation, 'Updated observation'), ...errors('400', '401', '404', '409', '429') },
  });
  route('recordObservationAnchor', {
    tags: ['analysis'],
    summary: 'Record how a marker was placed in the AR session (diagnostic; session-local, never reused)',
    request: {
      params: observations.ObservationIdParams,
      body: { required: true, content: { 'application/json': { schema: observations.RecordAnchorRequest } } },
    },
    responses: { '201': json(observations.AnchorRecorded, 'Anchor recorded'), ...errors('400', '401', '404', '429') },
  });
  route('createMeasurement', {
    tags: ['analysis'],
    summary: 'Add a measurement to an observation: the owner of a draft, or a contributor for a published one. Quantity must apply to the feature type and the unit to the quantity.',
    request: {
      params: observations.ObservationIdParams,
      body: { required: true, content: { 'application/json': { schema: facts.CreateMeasurementRequest } } },
    },
    responses: { '201': json(facts.Measurement, 'Measurement recorded'), ...errors('400', '401', '403', '404', '409', '429') },
  });
  route('createVerification', {
    tags: ['analysis'],
    summary: 'Confirm (still accurate), dispute, mark outdated or resolve a published observation — contributors only, never their own or one from a scan they made. 409 when the same verdict was already given.',
    request: {
      params: observations.ObservationIdParams,
      body: { required: true, content: { 'application/json': { schema: facts.CreateVerificationRequest } } },
    },
    responses: { '201': json(facts.VerificationRecorded, 'Verification recorded'), ...errors('400', '401', '403', '404', '409', '429') },
  });

  // ── Phase 04: presigned uploads (07 §4.8) ─────────────────────────────────
  route('createUpload', {
    tags: ['capture'],
    summary: 'Start a presigned photo/panorama upload (contributor). PUT the exact bytes to `upload.url` with `upload.headers`, then call completeUpload.',
    request: body(capture.CreateUploadRequest),
    responses: { '201': json(capture.UploadCreated, 'Upload slot'), ...errors('400', '401', '403', '404', '413', '415', '429') },
  });
  route('completeUpload', {
    tags: ['capture'],
    summary: 'Finish an upload: size and checksum check, magic-byte sniffing, re-encode without metadata, display (2048 px / 4096×2048) + 512 px thumbnail. 409 when the bytes were not PUT yet.',
    request: { params: capture.MediaIdParams },
    responses: { '200': json(capture.UploadCompleted, 'ready or rejected'), ...errors('400', '401', '404', '409', '429') },
  });

  // ── Phase 03: catalog, personal suitability, search (07 §4.2–4.4) ────────
  route('getCatalog', {
    tags: ['catalog'],
    summary: 'Requirement catalog, templates, feature types, mitigations and labelled reference values (cacheable)',
    responses: { '200': json(catalog.Catalog, 'Catalog'), ...errors('401', '429') },
  });
  route('queryPlaces', {
    tags: ['places'],
    summary: 'Places in a viewport with a personal suitability summary. The profile goes in the body and is never stored or logged.',
    request: { body: { required: true, content: { 'application/json': { schema: places.QueryPlacesRequest } } } },
    responses: { '200': json(places.QueryPlacesResponse, 'Places with personal status'), ...errors('400', '401', '429') },
  });
  route('searchPlaces', {
    tags: ['places'],
    summary: 'Name search (trigram similarity), optionally biased to `near=lat,lon`',
    request: { query: places.SearchPlacesQuery },
    responses: { '200': json(places.PlaceList, 'Matching places'), ...errors('400', '401', '429') },
  });
  route('evaluateSuitability', {
    tags: ['suitability'],
    summary: 'Deterministic personal results (status + reasons + coverage; no score) for up to 50 places. The profile is never stored or logged.',
    request: { body: { required: true, content: { 'application/json': { schema: suitability.EvaluateSuitabilityRequest } } } },
    responses: { '200': json(suitability.EvaluateSuitabilityResponse, 'One result per visible place'), ...errors('400', '401', '429') },
  });

  route('listPlaceReviews', {
    tags: ['places'],
    summary: 'Structured visitor reviews, newest first, with a summary. Shown apart from facts; never used by the engine.',
    request: { params: places.PlaceIdParams, query: reviews.ListReviewsQuery },
    responses: { '200': json(reviews.ReviewList, 'Reviews'), ...errors('400', '401', '404', '429') },
  });
  route('putMyReview', {
    tags: ['places'],
    summary: 'Create or replace my review of a place (one per user and place)',
    request: { params: places.PlaceIdParams, body: { required: true, content: { 'application/json': { schema: reviews.PutMyReviewRequest } } } },
    responses: { '200': json(reviews.Review, 'My review'), ...errors('400', '401', '404', '429') },
  });

  const generator = new OpenApiGeneratorV3(r.definitions);
  return generator.generateDocument({
    openapi: '3.0.3',
    info: {
      title: 'AccessLens API',
      version: CONTRACT_VERSION,
      description:
        'Contract v0 (frozen 2026-11-27; changes are additive only). Errors are RFC 9457 problem details (application/problem+json). Every response carries an X-Request-Id header.',
    },
    servers: [{ url: '/', description: 'Same host. Clients set the base URL from build configuration; paths include /v1.' }],
    security: [{ bearerAuth: [] }],
    tags: [{ name: 'health' }, { name: 'auth' }, { name: 'places' }, { name: 'analysis' }, { name: 'capture' }, { name: 'tours' }, { name: 'indoor' }],
  });
}
