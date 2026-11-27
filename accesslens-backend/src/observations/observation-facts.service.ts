/**
 * Measurements (P04-T10) and verifications (P03-T11) on an observation (07 §4.7, 06 §4.6).
 *
 * - A measurement can be added by the owner of a draft, or by any contributor to a published
 *   observation. The quantity must apply to the feature type and the unit to the quantity. Every
 *   method is stored; only the allowlisted ones are used for personal results (08 §6.1 rule 5).
 * - A verification is given by a contributor to a published observation that is not their own and
 *   not from a scan they made. `verification_level` is maintained here, in the same transaction
 *   (06 §4.6): any independent `confirm` → community_corroborated; one by a verifier/admin →
 *   professionally_verified. Disputes and outdated marks never raise the level; the engine reads
 *   them directly (08 §6.4 rule 4).
 */
import { Inject, Injectable } from '@nestjs/common';
import {
  type CreateMeasurementRequest,
  type CreateVerificationRequest,
  type FeatureType,
  type Measurement,
  MEASUREMENT_QUANTITIES_BY_FEATURE,
  MEASUREMENT_UNITS_BY_QUANTITY,
  RESULT_ELIGIBLE_MEASUREMENT_METHODS,
  type VerificationRecorded,
} from '@accesslens/contracts';
import { and, eq } from 'drizzle-orm';
import type { AuthUser } from '../auth/auth-user.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { type Database, DRIZZLE } from '../db/database.js';
import { measurements, verifications } from '../db/schema-facts.js';
import { mediaAssets, observations, scans } from '../db/schema-lens.js';
import { users } from '../db/schema.js';
import { PlacesService } from '../places/places.service.js';
import { PUBLISHER_ROLES } from './observations.service.js';

const ELIGIBLE = new Set<string>(RESULT_ELIGIBLE_MEASUREMENT_METHODS);
const PROFESSIONAL_ROLES = new Set(['verifier', 'admin']);
const FUTURE_TOLERANCE_MS = 5 * 60 * 1000;

type VerificationLevel = VerificationRecorded['verificationLevel'];

const isUniqueViolation = (e: unknown, constraint: string): boolean => {
  const err = (e as { cause?: unknown }).cause ?? e;
  return (err as { code?: string }).code === '23505' && (err as { constraint?: string }).constraint === constraint;
};

@Injectable()
export class ObservationFactsService {
  constructor(
    @Inject(DRIZZLE) private readonly db: Database,
    private readonly places: PlacesService,
  ) {}

  private async load(id: string) {
    const [row] = await this.db.select().from(observations).where(eq(observations.id, id)).limit(1);
    if (!row || (row.isFixture && !this.places.includeFixtures)) return null;
    return row;
  }

  async addMeasurement(user: AuthUser, id: string, body: CreateMeasurementRequest): Promise<Measurement> {
    const row = await this.load(id);
    const isOwner = row?.createdBy === user.id;
    // Drafts are owner-only (others get 404); hidden observations are invisible to everyone here.
    if (!row || row.visibility === 'hidden' || (row.visibility === 'private' && !isOwner)) {
      throw new ProblemException('not_found', 'No such observation.');
    }
    if (row.visibility === 'published' && !isOwner && !PUBLISHER_ROLES.includes(user.role)) {
      throw new ProblemException('forbidden', 'Only contributors can add measurements to published observations.');
    }
    if (row.reviewState === 'rejected') throw new ProblemException('stale_state', 'This observation was rejected.');

    const allowedQuantities: readonly string[] = MEASUREMENT_QUANTITIES_BY_FEATURE[row.featureType as FeatureType] ?? [];
    if (!allowedQuantities.includes(body.quantity)) {
      throw new ValidationProblemException([
        { pointer: '/body/quantity', message: `${body.quantity} cannot be measured on ${row.featureType}` },
      ]);
    }
    const allowedUnits: readonly string[] = MEASUREMENT_UNITS_BY_QUANTITY[body.quantity];
    if (!allowedUnits.includes(body.unit)) {
      throw new ValidationProblemException([{ pointer: '/body/unit', message: `${body.quantity} takes ${allowedUnits.join(' or ')}` }]);
    }
    if (body.quantity === 'step_count' && !Number.isInteger(body.value)) {
      throw new ValidationProblemException([{ pointer: '/body/value', message: 'step_count must be a whole number' }]);
    }
    const now = new Date();
    const measuredAt = body.measuredAt ? new Date(body.measuredAt) : now;
    if (measuredAt.getTime() > now.getTime() + FUTURE_TOLERANCE_MS) {
      throw new ValidationProblemException([{ pointer: '/body/measuredAt', message: 'must not be in the future' }]);
    }

    const [m] = await this.db
      .insert(measurements)
      .values({
        id: uuidv7(),
        observationId: row.id,
        quantity: body.quantity,
        value: body.value,
        unit: body.unit,
        method: body.method,
        uncertainty: body.uncertainty ?? null,
        measuredAt,
        measuredBy: user.id,
        deviceModel: body.deviceModel ?? null,
        note: body.note ?? null,
      })
      .returning();
    return {
      id: m!.id,
      observationId: m!.observationId,
      quantity: m!.quantity as Measurement['quantity'],
      value: Number(m!.value),
      unit: m!.unit as Measurement['unit'],
      method: m!.method as Measurement['method'],
      uncertainty: m!.uncertainty === null ? null : Number(m!.uncertainty),
      measuredAt: m!.measuredAt.toISOString(),
      usedForResults: ELIGIBLE.has(m!.method),
    };
  }

  async verify(user: AuthUser, id: string, body: CreateVerificationRequest): Promise<VerificationRecorded> {
    if (!PUBLISHER_ROLES.includes(user.role)) {
      throw new ProblemException('forbidden', 'Only contributors can verify observations.');
    }
    const row = await this.load(id);
    if (!row || row.visibility !== 'published') throw new ProblemException('not_found', 'No such observation.');
    if (row.createdBy === user.id || row.confirmedBy === user.id) {
      throw new ProblemException('forbidden', 'You cannot verify your own observation.');
    }
    if (row.scanId) {
      const [scan] = await this.db.select({ ownerId: scans.ownerId }).from(scans).where(eq(scans.id, row.scanId)).limit(1);
      if (scan?.ownerId === user.id) throw new ProblemException('forbidden', 'You cannot verify an observation from your own scan.');
    }
    if (body.verdict === 'resolved' && row.featureType !== 'obstruction') {
      throw new ValidationProblemException([{ pointer: '/body/verdict', message: 'resolved applies to obstructions only' }]);
    }
    if (body.evidenceMediaId) {
      const [media] = await this.db
        .select({ id: mediaAssets.id })
        .from(mediaAssets)
        .where(
          and(
            eq(mediaAssets.id, body.evidenceMediaId),
            eq(mediaAssets.ownerId, user.id),
            eq(mediaAssets.status, 'ready'),
            eq(mediaAssets.metadataStripped, true),
          ),
        )
        .limit(1);
      if (!media) throw new ProblemException('not_found', 'No such evidence media.');
    }

    const now = new Date();
    try {
      return await this.db.transaction(async (tx) => {
        const vid = uuidv7();
        await tx.insert(verifications).values({
          id: vid,
          observationId: row.id,
          verifierId: user.id,
          verdict: body.verdict,
          comment: body.comment ?? null,
          evidenceMediaId: body.evidenceMediaId ?? null,
          createdAt: now,
        });
        // Recompute from all confirmations (06 §4.6); the observation row is locked for the update.
        const [locked] = await tx
          .select({ level: observations.verificationLevel })
          .from(observations)
          .where(eq(observations.id, row.id))
          .for('update');
        const confirms = await tx
          .select({ role: users.role })
          .from(verifications)
          .innerJoin(users, eq(users.id, verifications.verifierId))
          .where(and(eq(verifications.observationId, row.id), eq(verifications.verdict, 'confirm')));
        let level = (locked?.level ?? row.verificationLevel) as VerificationLevel;
        if (confirms.some((c) => PROFESSIONAL_ROLES.has(c.role))) level = 'professionally_verified';
        else if (confirms.length > 0 && level !== 'professionally_verified') level = 'community_corroborated';
        if (level !== locked?.level) {
          await tx.update(observations).set({ verificationLevel: level, updatedAt: now }).where(eq(observations.id, row.id));
        }
        return { id: vid, observationId: row.id, verdict: body.verdict, createdAt: now.toISOString(), verificationLevel: level };
      });
    } catch (e) {
      if (isUniqueViolation(e, 'verifications_observation_id_verifier_id_verdict_unique')) {
        throw new ProblemException('conflict', 'You already gave this verdict for this observation.');
      }
      throw e;
    }
  }
}
