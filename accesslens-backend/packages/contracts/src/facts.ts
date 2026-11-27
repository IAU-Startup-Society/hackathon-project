/**
 * Enum registries for measurements, verifications and reviews (06 §4.6–4.7). Phase 03.
 * Single source for the CHECK constraints of migration 0007_p03_facts (test/integration/facts-schema.test.ts).
 */
import { z } from 'zod';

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
