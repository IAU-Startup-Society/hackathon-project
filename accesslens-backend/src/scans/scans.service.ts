/**
 * Scans, keyframes and analyses in PostgreSQL (P02-T02/T04/T05; replaces the Phase 01 in-memory store).
 * Frame flow (07 §5.1): auth → scan ownership → idempotency → limits/budget → sniff/re-encode/store
 * (MediaService) → scan_frames row → provider (AnalysisService.run) → ai_analyses row + suggested,
 * PRIVATE observations in one transaction → response. Failures are recorded as ai_analyses rows
 * with their status and error code; the keyframe stays so a retry with the same clientFrameId
 * re-runs the analysis without re-uploading state.
 */
import { randomBytes } from 'node:crypto';
import { Inject, Injectable, Logger } from '@nestjs/common';
import {
  ANALYSIS_PROMPT_VERSION,
  type CreateScanRequest,
  defaultTemporalClass,
  type FeatureType,
  type FrameMeta,
  type KeyframeAnalysisResponse,
  OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
  type ScanDetail,
  type ScanCreated,
} from '@accesslens/contracts';
import { and, asc, desc, eq, inArray, ne } from 'drizzle-orm';
import type { AuthUser } from '../auth/auth-user.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException } from '../common/problem/problem.js';
import { type Database, DRIZZLE } from '../db/database.js';
import { aiAnalyses, mediaAssets, observations, scanFrames, scans, spatialAnchors } from '../db/schema-lens.js';
import { AnalysisLimits } from '../analysis/analysis-limits.js';
import { AnalysisService, buildResponse } from '../analysis/analysis.service.js';
import { MediaService } from '../media/media.service.js';
import { toObservation, toSuggested } from '../observations/observation.mapper.js';
import { PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';
import { STORAGE_SERVICE, type StorageService } from '../storage/storage.service.js';

/** 06 §8: unpublished scans, keyframes and analyses are kept 7 days after last activity. */
export const SCAN_RETENTION_MS = 7 * 86_400_000;
export const MAX_FRAMES_PER_SCAN = 200;

export type ScanRow = typeof scans.$inferSelect;

export class RateLimitedException extends ProblemException {
  constructor(
    readonly retryAfterSeconds: number,
    detail: string,
  ) {
    super('rate_limited', detail);
  }
}

@Injectable()
export class ScansService {
  private readonly logger = new Logger(ScansService.name);
  /** 07 §3.3: one concurrent analysis per user (single API process). */
  private readonly inFlight = new Set<string>();

  constructor(
    @Inject(DRIZZLE) private readonly db: Database,
    @Inject(STORAGE_SERVICE) private readonly storage: StorageService,
    private readonly media: MediaService,
    private readonly analysis: AnalysisService,
    private readonly limits: AnalysisLimits,
    private readonly placesRepo: PlacesRepository,
    private readonly places: PlacesService,
  ) {}

  async assertPlaceAndCheckpoint(placeId: string | undefined | null, checkpointId: string | undefined | null): Promise<void> {
    const include = this.places.includeFixtures;
    if (placeId && !(await this.placesRepo.findById(placeId, include))) {
      throw new ProblemException('not_found', 'No such place.');
    }
    if (checkpointId && !(await this.placesRepo.checkpointExists(checkpointId, placeId ?? undefined, include))) {
      throw new ProblemException('not_found', 'No such checkpoint for this place.');
    }
  }

  async create(user: AuthUser, body: CreateScanRequest): Promise<ScanCreated> {
    await this.assertPlaceAndCheckpoint(body.placeId, body.checkpointId);
    const now = Date.now();
    const [row] = await this.db
      .insert(scans)
      .values({
        id: uuidv7(now),
        ownerId: user.id,
        placeId: body.placeId ?? null,
        checkpointId: body.checkpointId ?? null,
        deviceTier: body.deviceTier,
        appVersion: body.appVersion,
        arSessionId: body.arSessionId ?? null,
        retentionUntil: new Date(now + SCAN_RETENTION_MS),
      })
      .returning();
    return { id: row!.id, retentionUntil: row!.retentionUntil.toISOString() };
  }

  /** Only the owner sees a live scan; everyone else gets the same answer as for a missing one. */
  async findOwned(id: string, ownerId: string): Promise<ScanRow | null> {
    const [row] = await this.db
      .select()
      .from(scans)
      .where(and(eq(scans.id, id), eq(scans.ownerId, ownerId), ne(scans.status, 'abandoned')))
      .limit(1);
    if (!row) return null;
    if (row.status !== 'published' && row.retentionUntil <= new Date()) return null;
    return row;
  }

  async requireOwned(id: string, ownerId: string): Promise<ScanRow> {
    const scan = await this.findOwned(id, ownerId);
    if (!scan) throw new ProblemException('not_found', 'No such scan.');
    return scan;
  }

  /** Activity extends retention of an unpublished scan and its private keyframes (06 §8). */
  private async touch(scan: ScanRow): Promise<void> {
    if (scan.status === 'published') return;
    const until = new Date(Date.now() + SCAN_RETENTION_MS);
    await this.db.update(scans).set({ retentionUntil: until }).where(eq(scans.id, scan.id));
  }

  async analyzeFrame(user: AuthUser, scanId: string, image: Buffer, meta: FrameMeta, signal?: AbortSignal): Promise<KeyframeAnalysisResponse> {
    const scan = await this.requireOwned(scanId, user.id);

    const [existing] = await this.db
      .select()
      .from(scanFrames)
      .where(and(eq(scanFrames.scanId, scan.id), eq(scanFrames.clientFrameId, meta.clientFrameId)))
      .limit(1);
    if (existing) {
      const replay = await this.replay(existing.id);
      if (replay) return replay; // idempotent retry
    } else {
      const count = await this.db.$count(scanFrames, eq(scanFrames.scanId, scan.id));
      if (count >= MAX_FRAMES_PER_SCAN) throw new ProblemException('conflict', 'This scan has reached its frame limit; start a new scan.');
    }

    if (this.inFlight.has(user.id)) throw new ProblemException('analysis_in_progress');
    this.inFlight.add(user.id);
    try {
      const verdict = await this.limits.check(user, { costsMoney: !this.analysis.isFixture });
      if (!verdict.ok && verdict.code === 'rate_limited') throw new RateLimitedException(verdict.retryAfterSeconds, verdict.detail);

      // Store the keyframe (re-encoded, metadata-free) and the frame row, unless this is a retry of a stored frame.
      let frameId: string;
      let jpeg: Buffer;
      if (existing) {
        frameId = existing.id;
        const [asset] = await this.db.select().from(mediaAssets).where(eq(mediaAssets.id, existing.mediaAssetId)).limit(1);
        const bytes = asset ? await this.media.readBytes(asset) : null;
        if (!bytes) throw new ProblemException('not_found', 'The stored keyframe is gone; capture a new frame.');
        jpeg = bytes;
      } else {
        const stored = await this.media.storeImage({
          ownerId: user.id,
          kind: 'keyframe',
          bytes: image,
          placeId: scan.placeId,
          capturedAt: new Date(meta.capturedAt),
          retentionUntil: new Date(Date.now() + SCAN_RETENTION_MS),
          isFixture: false,
          expectSize: { width: meta.imageWidth, height: meta.imageHeight },
        });
        jpeg = stored.jpeg;
        frameId = uuidv7();
        await this.db.insert(scanFrames).values({
          id: frameId,
          scanId: scan.id,
          mediaAssetId: stored.asset.id,
          clientFrameId: meta.clientFrameId,
          capturedAt: new Date(meta.capturedAt),
          imageWidth: meta.imageWidth,
          imageHeight: meta.imageHeight,
          orientation: meta.orientation,
          cameraIntrinsics: meta.cameraIntrinsics ?? null,
          sensorWidth: meta.sensorWidth ?? null,
          sensorHeight: meta.sensorHeight ?? null,
          trackingState: meta.trackingState ?? null,
          hasSceneDepth: meta.hasSceneDepth ?? false,
          // deviceLocation is deliberately not stored: nearby-place suggestion is not built, so we
          // do not keep a location we do not use (data minimisation, 06 §8 / 10 §5).
        });
      }
      await this.touch(scan);

      if (!verdict.ok) {
        await this.recordFailure(frameId, 'budget_exceeded', 'analysis_budget_exceeded', null, 0);
        throw new ProblemException('analysis_budget_exceeded', verdict.detail);
      }

      const run = await this.analysis.run(
        { jpeg, width: meta.imageWidth, height: meta.imageHeight, checkpointTypeHint: meta.checkpointTypeHint },
        signal,
      );
      if (!run.ok) {
        await this.recordFailure(frameId, run.status, run.problem, run.raw, run.latencyMs);
        throw new ProblemException(
          run.problem,
          run.problem === 'analysis_provider_unavailable' ? 'The analysis service is not available.' : undefined,
        );
      }

      const analysisId = uuidv7();
      const rawKey = run.raw === undefined ? null : await this.storeRaw(run.raw);
      const observedAt = new Date(meta.capturedAt);
      const isFixture = this.analysis.isFixture;
      // Time-ordered ids in model order, so a replay (ordered by id) returns the same order.
      const idBase = Date.now();
      const rows = await this.db.transaction(async (tx) => {
        await tx.insert(aiAnalyses).values({
          id: analysisId,
          scanFrameId: frameId,
          provider: this.analysis.providerId,
          model: run.model,
          promptVersion: ANALYSIS_PROMPT_VERSION,
          schemaVersion: run.canonical.schemaVersion,
          status: 'succeeded',
          sceneType: run.canonical.sceneType,
          sceneQuality: run.canonical.sceneQuality,
          latencyMs: run.latencyMs,
          inputTokens: run.usage.inputTokens ?? null,
          outputTokens: run.usage.outputTokens ?? null,
          costEstimateMicroUsd: run.costEstimateMicroUsd,
          rawOutputKey: rawKey,
          isFixture,
          sceneTextFlagged: run.sceneTextFlagged,
        });
        if (run.canonical.observations.length === 0) return [];
        return tx
          .insert(observations)
          .values(
            run.canonical.observations.map((o, i) => ({
              id: uuidv7(idBase + i),
              placeId: scan.placeId,
              checkpointId: scan.checkpointId,
              scanId: scan.id,
              scanFrameId: frameId,
              aiAnalysisId: analysisId,
              featureType: o.featureType,
              attributes: o.attributes as Record<string, unknown>,
              attributesSchemaVersion: OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
              origin: 'ai_suggested',
              reviewState: 'suggested',
              visibility: 'private',
              regionHint: o.regionHint ? { evidenceFrameId: frameId, bbox: o.regionHint.bbox as [number, number, number, number], source: 'model' as const } : null,
              temporalClass: defaultTemporalClass(o.featureType as FeatureType),
              observedAt,
              createdBy: user.id,
              isFixture,
              aiVisibility: o.visibility,
              aiLimitations: o.limitations,
            })),
          )
          .returning();
      });

      return buildResponse({
        frameId,
        analysisId,
        provider: this.analysis.providerId,
        model: run.model,
        latencyMs: run.latencyMs,
        isFixture,
        sceneType: run.canonical.sceneType,
        sceneQuality: run.canonical.sceneQuality,
        sceneTextFlagged: run.sceneTextFlagged,
        observations: rows.map(toSuggested),
      });
    } finally {
      this.inFlight.delete(user.id);
    }
  }

  /** Rebuilds the stored response of a frame's latest succeeded analysis, or null if there is none. */
  private async replay(frameId: string): Promise<KeyframeAnalysisResponse | null> {
    const [a] = await this.db
      .select()
      .from(aiAnalyses)
      .where(and(eq(aiAnalyses.scanFrameId, frameId), eq(aiAnalyses.status, 'succeeded')))
      .orderBy(desc(aiAnalyses.createdAt))
      .limit(1);
    if (!a) return null;
    const rows = await this.db
      .select()
      .from(observations)
      .where(and(eq(observations.aiAnalysisId, a.id), eq(observations.origin, 'ai_suggested')))
      .orderBy(asc(observations.id));
    return buildResponse({
      frameId,
      analysisId: a.id,
      provider: a.provider as KeyframeAnalysisResponse['provider'],
      model: a.model,
      latencyMs: a.latencyMs ?? 0,
      isFixture: a.isFixture,
      sceneType: a.sceneType as KeyframeAnalysisResponse['sceneType'],
      sceneQuality: a.sceneQuality as KeyframeAnalysisResponse['sceneQuality'],
      sceneTextFlagged: a.sceneTextFlagged,
      observations: rows.map(toSuggested),
    });
  }

  private async recordFailure(
    frameId: string,
    status: 'invalid_output' | 'provider_error' | 'timeout' | 'budget_exceeded',
    errorCode: string,
    raw: unknown,
    latencyMs: number,
  ): Promise<void> {
    try {
      const rawKey = raw === undefined || raw === null ? null : await this.storeRaw(raw);
      await this.db.insert(aiAnalyses).values({
        id: uuidv7(),
        scanFrameId: frameId,
        provider: this.analysis.providerId,
        model: '-',
        promptVersion: ANALYSIS_PROMPT_VERSION,
        schemaVersion: '1.0',
        status,
        latencyMs,
        errorCode,
        rawOutputKey: rawKey,
        isFixture: this.analysis.isFixture,
        costEstimateMicroUsd: 0,
      });
    } catch (e) {
      this.logger.error({ err: (e as Error).message }, 'Could not record a failed analysis');
    }
  }

  /** Raw provider output, private, for debugging/evaluation (06 §8: 72 h; purge job is Phase 06). No image bytes. */
  private async storeRaw(raw: unknown): Promise<string> {
    const key = `analysis-raw/${randomBytes(16).toString('hex')}.json`;
    await this.storage.put(key, Buffer.from(JSON.stringify(raw)), 'application/json');
    return key;
  }

  async detail(user: AuthUser, scanId: string): Promise<ScanDetail> {
    const scan = await this.requireOwned(scanId, user.id);
    const frames = await this.db.select().from(scanFrames).where(eq(scanFrames.scanId, scan.id)).orderBy(asc(scanFrames.createdAt));
    const frameIds = frames.map((f) => f.id);
    const analyses = frameIds.length
      ? await this.db.select().from(aiAnalyses).where(inArray(aiAnalyses.scanFrameId, frameIds)).orderBy(asc(aiAnalyses.createdAt))
      : [];
    const obs = await this.db
      .select()
      .from(observations)
      .where(and(eq(observations.scanId, scan.id), eq(observations.createdBy, user.id)))
      .orderBy(asc(observations.id));
    const methods = await this.latestPlacementMethods(obs.map((o) => o.id));
    return {
      id: scan.id,
      placeId: scan.placeId,
      checkpointId: scan.checkpointId,
      deviceTier: scan.deviceTier as ScanDetail['deviceTier'],
      status: scan.status as ScanDetail['status'],
      retentionUntil: scan.retentionUntil.toISOString(),
      createdAt: scan.createdAt.toISOString(),
      frames: frames.map((f) => ({
        id: f.id,
        clientFrameId: f.clientFrameId,
        capturedAt: f.capturedAt.toISOString(),
        imageWidth: f.imageWidth,
        imageHeight: f.imageHeight,
        orientation: f.orientation as ScanDetail['frames'][number]['orientation'],
        mediaId: f.mediaAssetId,
        analyses: analyses
          .filter((a) => a.scanFrameId === f.id)
          .map((a) => ({
            id: a.id,
            status: a.status as ScanDetail['frames'][number]['analyses'][number]['status'],
            provider: a.provider as ScanDetail['frames'][number]['analyses'][number]['provider'],
            model: a.model,
            promptVersion: a.promptVersion,
            isFixture: a.isFixture,
            latencyMs: a.latencyMs,
            sceneType: a.sceneType as ScanDetail['frames'][number]['analyses'][number]['sceneType'],
            sceneQuality: a.sceneQuality as ScanDetail['frames'][number]['analyses'][number]['sceneQuality'],
            errorCode: a.errorCode,
            createdAt: a.createdAt.toISOString(),
          })),
      })),
      observations: obs.map((o) => toObservation(o, methods.get(o.id) ?? null)),
    };
  }

  async latestPlacementMethods(observationIds: string[]): Promise<Map<string, ReturnType<typeof toObservation>['placementMethod']>> {
    const out = new Map<string, ReturnType<typeof toObservation>['placementMethod']>();
    if (observationIds.length === 0) return out;
    const rows = await this.db
      .select({ observationId: spatialAnchors.observationId, method: spatialAnchors.placementMethod, createdAt: spatialAnchors.createdAt })
      .from(spatialAnchors)
      .where(inArray(spatialAnchors.observationId, observationIds))
      .orderBy(asc(spatialAnchors.createdAt));
    for (const r of rows) out.set(r.observationId, r.method as NonNullable<ReturnType<typeof toObservation>['placementMethod']>);
    return out;
  }

  /**
   * Deletes the scan's private data now (07 §4.6): unpublished observations, private keyframes
   * (objects and rows marked deleted), analyses and frames. Published observations and public
   * media stay (they lose their link to the scan).
   */
  async delete(user: AuthUser, scanId: string): Promise<void> {
    const scan = await this.requireOwned(scanId, user.id);
    const frames = await this.db.select().from(scanFrames).where(eq(scanFrames.scanId, scan.id));
    const mediaIds = frames.map((f) => f.mediaAssetId);
    const privateMedia = mediaIds.length
      ? await this.db
          .select()
          .from(mediaAssets)
          .where(and(inArray(mediaAssets.id, mediaIds), eq(mediaAssets.visibility, 'private')))
      : [];
    await this.db.transaction(async (tx) => {
      await tx.delete(observations).where(and(eq(observations.scanId, scan.id), ne(observations.visibility, 'published')));
      await tx.delete(scans).where(eq(scans.id, scan.id)); // cascades to frames → analyses
    });
    for (const m of privateMedia) await this.media.delete(m);
  }
}
