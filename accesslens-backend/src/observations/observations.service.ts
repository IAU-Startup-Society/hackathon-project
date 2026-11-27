/**
 * Human review, manual entry, anchor records and publication (P02-T06, 07 §4.7, 06 §5, §7.1).
 * Authorization is checked here on every call (07 §3.2): drafts are owner-only (others get 404),
 * publishing needs a contributor role, and the database constraints back the trust rules up.
 */
import { Inject, Injectable } from '@nestjs/common';
import {
  type CreateManualObservationRequest,
  defaultTemporalClass,
  type FeatureType,
  filterAttributes,
  HUMAN_ONLY_ATTRIBUTES,
  type Observation,
  OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
  type ObservationAttributes,
  type PublishScanRequest,
  type PublishScanResponse,
  type RecordAnchorRequest,
  type AnchorRecorded,
  type ReviewObservationRequest,
  type UserRole,
} from '@accesslens/contracts';
import { and, eq, inArray } from 'drizzle-orm';
import type { AuthUser } from '../auth/auth-user.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { type Database, DRIZZLE } from '../db/database.js';
import { mediaAssets, observations, scanFrames, scans, spatialAnchors } from '../db/schema-lens.js';
import { PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';
import { type ObservationRow, toObservation } from './observation.mapper.js';

/** Roles that may publish (07 §3.2). */
export const PUBLISHER_ROLES: readonly UserRole[] = ['contributor', 'verifier', 'moderator', 'admin'];

const HUMAN_ONLY = new Set<string>(HUMAN_ONLY_ATTRIBUTES);

type PublishSkipCode = PublishScanResponse['skipped'][number]['code'];

/** Merge with `null` clearing a value; `undefined` keys are ignored. */
function mergeAttributes(base: Record<string, unknown>, patch: ObservationAttributes | undefined): Record<string, unknown> {
  const out = { ...base };
  for (const [k, v] of Object.entries(patch ?? {})) {
    if (v === undefined) continue;
    if (v === null) delete out[k];
    else out[k] = v;
  }
  return out;
}

@Injectable()
export class ObservationsService {
  constructor(
    @Inject(DRIZZLE) private readonly db: Database,
    private readonly placesRepo: PlacesRepository,
    private readonly places: PlacesService,
  ) {}

  private async ownedDraftOrPublished(id: string, user: AuthUser): Promise<ObservationRow> {
    const [row] = await this.db
      .select()
      .from(observations)
      .where(and(eq(observations.id, id), eq(observations.createdBy, user.id)))
      .limit(1);
    if (!row) throw new ProblemException('not_found', 'No such observation.');
    return row;
  }

  private async assertPlaceCheckpoint(placeId: string | null, checkpointId: string | null): Promise<void> {
    const include = this.places.includeFixtures;
    if (placeId && !(await this.placesRepo.findById(placeId, include))) throw new ProblemException('not_found', 'No such place.');
    if (checkpointId && !placeId) {
      throw new ValidationProblemException([{ pointer: '/body/checkpointId', message: 'needs a placeId' }]);
    }
    if (checkpointId && !(await this.placesRepo.checkpointExists(checkpointId, placeId ?? undefined, include))) {
      throw new ProblemException('not_found', 'No such checkpoint for this place.');
    }
  }

  async review(user: AuthUser, id: string, body: ReviewObservationRequest): Promise<Observation> {
    const row = await this.ownedDraftOrPublished(id, user);
    if (row.visibility !== 'private') throw new ProblemException('stale_state', 'This observation is already published.');

    const placeId = body.placeId ?? row.placeId;
    const checkpointId = body.checkpointId ?? (body.placeId && body.placeId !== row.placeId ? null : row.checkpointId);
    await this.assertPlaceCheckpoint(placeId, checkpointId);

    const now = new Date();
    if (body.action === 'reject') {
      const [updated] = await this.db
        .update(observations)
        .set({ reviewState: 'rejected', confirmedBy: null, confirmedAt: null, updatedAt: now })
        .where(eq(observations.id, row.id))
        .returning();
      return toObservation(updated!);
    }

    const featureType = (body.featureType ?? row.featureType) as FeatureType;
    const merged = mergeAttributes(row.attributes, body.attributes);
    const attributes = filterAttributes(featureType, merged as ObservationAttributes);
    // "corrected" = the person changed the type or a visual attribute; adding a human-only answer
    // (e.g. stepFreeRoute) to a confirmed suggestion is still a confirmation (07 §5.2).
    const visualChanged = Object.keys({ ...row.attributes, ...attributes }).some(
      (k) => !HUMAN_ONLY.has(k) && JSON.stringify(row.attributes[k] ?? null) !== JSON.stringify((attributes as Record<string, unknown>)[k] ?? null),
    );
    const typeChanged = featureType !== row.featureType;
    if (body.action === 'correct' && !typeChanged && !visualChanged && body.temporalClass === undefined) {
      throw new ValidationProblemException([{ pointer: '/body', message: 'correct needs a changed featureType or attributes' }]);
    }
    const corrected = body.action === 'correct' || typeChanged || visualChanged;
    const [updated] = await this.db
      .update(observations)
      .set({
        featureType,
        attributes: attributes as Record<string, unknown>,
        attributesSchemaVersion: OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
        reviewState: corrected ? 'corrected' : 'confirmed',
        temporalClass: body.temporalClass ?? (typeChanged ? defaultTemporalClass(featureType) : row.temporalClass),
        placeId,
        checkpointId,
        confirmedBy: user.id,
        confirmedAt: now,
        updatedAt: now,
      })
      .where(eq(observations.id, row.id))
      .returning();
    return toObservation(updated!, await this.latestMethod(row.id));
  }

  async createManual(user: AuthUser, scanId: string, body: CreateManualObservationRequest): Promise<Observation> {
    const [scan] = await this.db
      .select()
      .from(scans)
      .where(and(eq(scans.id, scanId), eq(scans.ownerId, user.id)))
      .limit(1);
    if (!scan || scan.status === 'abandoned' || (scan.status !== 'published' && scan.retentionUntil <= new Date())) {
      throw new ProblemException('not_found', 'No such scan.');
    }
    const placeId = body.placeId ?? scan.placeId;
    const checkpointId = body.checkpointId ?? (body.placeId && body.placeId !== scan.placeId ? null : scan.checkpointId);
    await this.assertPlaceCheckpoint(placeId, checkpointId);

    let regionHint: ObservationRow['regionHint'] = null;
    if (body.bbox && !body.evidenceFrameId) {
      throw new ValidationProblemException([{ pointer: '/body/evidenceFrameId', message: 'a bbox needs its evidence frame' }]);
    }
    if (body.evidenceFrameId) {
      const [frame] = await this.db
        .select({ id: scanFrames.id })
        .from(scanFrames)
        .where(and(eq(scanFrames.id, body.evidenceFrameId), eq(scanFrames.scanId, scan.id)))
        .limit(1);
      if (!frame) throw new ProblemException('not_found', 'No such frame in this scan.');
      if (body.bbox) {
        const [x0, y0, x1, y1] = body.bbox as [number, number, number, number];
        if (!(x0 < x1 && y0 < y1)) throw new ValidationProblemException([{ pointer: '/body/bbox', message: 'must be [x0, y0, x1, y1] with x0 < x1, y0 < y1' }]);
        regionHint = { evidenceFrameId: frame.id, bbox: [x0, y0, x1, y1], source: 'user' };
      }
    }
    const now = new Date();
    const featureType = body.featureType;
    const [row] = await this.db
      .insert(observations)
      .values({
        id: uuidv7(),
        placeId,
        checkpointId,
        scanId: scan.id,
        scanFrameId: body.evidenceFrameId ?? null,
        featureType,
        attributes: filterAttributes(featureType, body.attributes ?? {}) as Record<string, unknown>,
        attributesSchemaVersion: OBSERVATION_ATTRIBUTES_SCHEMA_VERSION,
        origin: 'manual',
        reviewState: 'confirmed',
        visibility: 'private',
        regionHint,
        temporalClass: defaultTemporalClass(featureType),
        observedAt: body.observedAt ? new Date(body.observedAt) : now,
        createdBy: user.id,
        confirmedBy: user.id,
        confirmedAt: now,
        isFixture: false,
      })
      .returning();
    return toObservation(row!);
  }

  async recordAnchor(user: AuthUser, id: string, body: RecordAnchorRequest): Promise<AnchorRecorded> {
    const row = await this.ownedDraftOrPublished(id, user);
    if (body.frameKind !== 'ar_session') {
      // MVP: only session-local anchors; persistent frames are Phase 07 (09 §4, ADR-021).
      throw new ValidationProblemException([{ pointer: '/body/frameKind', message: 'only ar_session is supported in this version' }]);
    }
    if (body.placementMethod === 'map_pin') {
      throw new ValidationProblemException([{ pointer: '/body/placementMethod', message: 'map_pin is not an AR placement' }]);
    }
    const anchorId = uuidv7();
    await this.db.insert(spatialAnchors).values({
      id: anchorId,
      observationId: row.id,
      frameKind: 'ar_session',
      frameRef: body.frameRef,
      transform: body.transform,
      placementMethod: body.placementMethod,
      trackingState: body.trackingState ?? null,
      deviceModel: body.deviceModel ?? null,
      // uncertainty_m stays null: it is never invented (06 §6).
    });
    return { id: anchorId, observationId: row.id, placementMethod: body.placementMethod };
  }

  private async latestMethod(observationId: string): Promise<Observation['placementMethod']> {
    const rows = await this.db
      .select({ method: spatialAnchors.placementMethod, createdAt: spatialAnchors.createdAt })
      .from(spatialAnchors)
      .where(eq(spatialAnchors.observationId, observationId));
    rows.sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime());
    return (rows.at(-1)?.method as Observation['placementMethod']) ?? null;
  }

  /**
   * Publishes confirmed/corrected observations of one scan (07 §4.7): re-checks role, ownership,
   * review state, place/checkpoint and fixture provenance for each item; returns what was skipped.
   * Fixture-derived observations never reach a real place (06 §1 principle 5).
   */
  async publish(user: AuthUser, scanId: string, body: PublishScanRequest): Promise<PublishScanResponse> {
    if (!PUBLISHER_ROLES.includes(user.role)) {
      throw new ProblemException('forbidden', 'Only contributors can publish. Your findings stay saved privately.');
    }
    const [scan] = await this.db
      .select()
      .from(scans)
      .where(and(eq(scans.id, scanId), eq(scans.ownerId, user.id)))
      .limit(1);
    if (!scan || scan.status === 'abandoned' || (scan.status !== 'published' && scan.retentionUntil <= new Date())) {
      throw new ProblemException('not_found', 'No such scan.');
    }
    const include = this.places.includeFixtures;
    if (body.placeId || body.checkpointId) await this.assertPlaceCheckpoint(body.placeId ?? scan.placeId, body.checkpointId ?? null);

    const ids = [...new Set(body.observationIds)];
    const rows = await this.db
      .select()
      .from(observations)
      .where(and(inArray(observations.id, ids), eq(observations.scanId, scan.id), eq(observations.createdBy, user.id)));
    const byId = new Map(rows.map((r) => [r.id, r]));

    const published: string[] = [];
    const skipped: { id: string; code: PublishSkipCode }[] = [];
    const publishedFrames = new Set<string>();
    const placeFixture = new Map<string, boolean>();
    const now = new Date();

    return this.db.transaction(async (tx) => {
      for (const id of ids) {
        const row = byId.get(id);
        if (!row) {
          skipped.push({ id, code: 'not_found' });
          continue;
        }
        if (row.visibility === 'published') {
          skipped.push({ id, code: 'already_published' });
          continue;
        }
        if (row.reviewState === 'rejected') {
          skipped.push({ id, code: 'rejected' });
          continue;
        }
        if (row.reviewState === 'suggested' || !row.confirmedBy) {
          skipped.push({ id, code: 'not_reviewed' });
          continue;
        }
        const placeId = row.placeId ?? body.placeId ?? scan.placeId;
        if (!placeId) {
          skipped.push({ id, code: 'no_place' });
          continue;
        }
        const checkpointId = row.checkpointId ?? (placeId === (body.placeId ?? scan.placeId) ? (body.checkpointId ?? scan.checkpointId) : null);
        if (checkpointId && !(await this.placesRepo.checkpointExists(checkpointId, placeId, include))) {
          skipped.push({ id, code: 'checkpoint_mismatch' });
          continue;
        }
        if (!placeFixture.has(placeId)) {
          const place = await this.placesRepo.findById(placeId, include);
          placeFixture.set(placeId, place?.is_fixture ?? false);
        }
        if (row.isFixture && !placeFixture.get(placeId)) {
          skipped.push({ id, code: 'fixture_data' });
          continue;
        }
        await tx
          .update(observations)
          .set({
            visibility: 'published',
            publishedAt: now,
            placeId,
            checkpointId,
            verificationLevel: 'contributor_confirmed',
            updatedAt: now,
          })
          .where(eq(observations.id, row.id));
        published.push(row.id);
        if (row.scanFrameId) publishedFrames.add(row.scanFrameId);
      }

      // Evidence images: only keyframes of this scan that back a published observation. The
      // contributor's attestation (no identifiable people, permitted, not sensitive) is the review.
      const publishedMediaIds: string[] = [];
      const skippedMediaIds: string[] = [];
      const wanted = [...new Set(body.mediaIds ?? [])];
      if (wanted.length) {
        const frames = await tx
          .select({ id: scanFrames.id, mediaAssetId: scanFrames.mediaAssetId })
          .from(scanFrames)
          .where(and(eq(scanFrames.scanId, scan.id), inArray(scanFrames.mediaAssetId, wanted)));
        for (const mediaId of wanted) {
          const frame = frames.find((f) => f.mediaAssetId === mediaId);
          if (!frame || !publishedFrames.has(frame.id)) {
            skippedMediaIds.push(mediaId);
            continue;
          }
          const [m] = await tx
            .update(mediaAssets)
            .set({ visibility: 'public', redactionStatus: 'reviewed', retentionUntil: null })
            .where(
              and(
                eq(mediaAssets.id, mediaId),
                eq(mediaAssets.ownerId, user.id),
                eq(mediaAssets.status, 'ready'),
                eq(mediaAssets.metadataStripped, true),
              ),
            )
            .returning({ id: mediaAssets.id });
          (m ? publishedMediaIds : skippedMediaIds).push(mediaId);
        }
      }
      if (published.length) await tx.update(scans).set({ status: 'published' }).where(eq(scans.id, scan.id));
      return { published, skipped, publishedMediaIds, skippedMediaIds };
    });
  }
}
