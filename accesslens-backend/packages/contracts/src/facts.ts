/**
 * Enum registries for measurements, verifications and reviews (06 §4.6–4.7). Phase 03.
 * Single source for the CHECK constraints of migration 0007_p03_facts (test/integration/facts-schema.test.ts).
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';
import type { FeatureType } from './registry.js';

export const MEASUREMENT_QUANTITIES = ['clear_width', 'slope', 'step_height', 'step_count', 'threshold_height', 'turning_diameter', 'ramp_length'] as const;
export const MeasurementQuantity = z.enum(MEASUREMENT_QUANTITIES).meta({ id: 'MeasurementQuantity' });

export const MEASUREMENT_UNITS = ['cm', 'mm', 'percent', 'degrees', 'count'] as const;
export const MeasurementUnit = z.enum(MEASUREMENT_UNITS).meta({ id: 'MeasurementUnit' });

/** Units allowed per quantity (DB CHECK `measurements_unit_matches_quantity`). */
export const MEASUREMENT_UNITS_BY_QUANTITY = {
  clear_width: ['cm', 'mm'],
  slope: ['percent', 'degrees'],
  step_height: ['cm', 'mm'],
  step_count: ['count'],
  threshold_height: ['cm', 'mm'],
  turning_diameter: ['cm', 'mm'],
  ramp_length: ['cm', 'mm'],
} as const satisfies Record<(typeof MEASUREMENT_QUANTITIES)[number], readonly (typeof MEASUREMENT_UNITS)[number][]>;

export const MEASUREMENT_METHODS = [
  'tape_measure', 'laser_measure', 'digital_level', 'inclinometer_app', 'ar_measure_lidar', 'ar_measure', 'visual_estimate', 'venue_declared',
] as const;
export const MeasurementMethod = z.enum(MEASUREMENT_METHODS).meta({ id: 'MeasurementMethod' });

export const VERIFICATION_VERDICTS = ['confirm', 'dispute', 'outdated', 'resolved'] as const;
export const VerificationVerdict = z.enum(VERIFICATION_VERDICTS).meta({ id: 'VerificationVerdict' });

export const REVIEW_MODERATION_STATES = ['visible', 'flagged', 'removed'] as const;

// ── API: measurements and verifications on an observation (07 §4.7; P04-T10, P03-T11) ────

/**
 * Quantities that can be measured on each feature type. Feature types not listed take no
 * measurement. Mirrors the engine's measurement routing (08 §6.3) plus the quantities a person
 * may record for later use (step height, ramp length, threshold height).
 */
export const MEASUREMENT_QUANTITIES_BY_FEATURE: Partial<Record<FeatureType, readonly (typeof MEASUREMENT_QUANTITIES)[number][]>> = {
  entrance: ['clear_width', 'threshold_height'],
  door: ['clear_width', 'threshold_height'],
  threshold: ['threshold_height'],
  accessible_restroom: ['clear_width', 'turning_diameter'],
  passage: ['clear_width'],
  passage_narrowing: ['clear_width'],
  ramp: ['slope', 'ramp_length'],
  curb_ramp: ['slope'],
  stairs: ['step_height', 'step_count'],
  step: ['step_height', 'step_count'],
};

/** Methods whose measurements count for personal results (08 §6.1 rule 5). Others are kept but not used. */
export const RESULT_ELIGIBLE_MEASUREMENT_METHODS = ['tape_measure', 'laser_measure', 'digital_level', 'inclinometer_app', 'venue_declared'] as const;

export const CreateMeasurementRequest = z.object({
  quantity: MeasurementQuantity,
  value: z.number().min(0).max(100000),
  unit: MeasurementUnit,
  method: MeasurementMethod,
  /** ± in the same unit; absent = the method default (08 §6.4). */
  uncertainty: z.number().min(0).max(10000).optional(),
  /** Defaults to now; not more than 5 minutes in the future. */
  measuredAt: Timestamp.optional(),
  /** e.g. "iPhone14,5". No device identifiers. */
  deviceModel: z.string().min(1).max(64).optional(),
  note: z.string().min(1).max(500).optional(),
}).meta({ id: 'CreateMeasurementRequest' });
export type CreateMeasurementRequest = z.infer<typeof CreateMeasurementRequest>;

export const Measurement = z.object({
  id: Uuid,
  observationId: Uuid,
  quantity: MeasurementQuantity,
  value: z.number(),
  unit: MeasurementUnit,
  method: MeasurementMethod,
  uncertainty: z.number().min(0).nullable(),
  measuredAt: Timestamp,
  /** False for visual estimates and AR measurements: kept, but not used for personal results. */
  usedForResults: z.boolean(),
}).meta({ id: 'Measurement' });
export type Measurement = z.infer<typeof Measurement>;

export const CreateVerificationRequest = z.object({
  /** `confirm` = "still accurate"; `dispute` = "this is wrong"; `outdated` = "no longer true"; `resolved` = obstruction gone (obstructions only). */
  verdict: VerificationVerdict,
  comment: z.string().min(1).max(1000).optional(),
  /** A ready, metadata-free media asset of the caller (optional evidence). */
  evidenceMediaId: Uuid.optional(),
}).meta({ id: 'CreateVerificationRequest' });
export type CreateVerificationRequest = z.infer<typeof CreateVerificationRequest>;

export const VerificationRecorded = z.object({
  id: Uuid,
  observationId: Uuid,
  verdict: VerificationVerdict,
  createdAt: Timestamp,
  /** The observation's level after this verification (maintained by the API, 06 §4.6). */
  verificationLevel: z.enum(['none', 'contributor_confirmed', 'community_corroborated', 'professionally_verified']),
}).meta({ id: 'VerificationRecorded' });
export type VerificationRecorded = z.infer<typeof VerificationRecorded>;
