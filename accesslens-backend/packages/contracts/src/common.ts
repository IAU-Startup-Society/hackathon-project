import { z } from 'zod';

/** UUID string (the API issues UUIDv7). */
export const Uuid = z.uuid();

/** RFC 3339 UTC timestamp, e.g. `2026-11-27T12:00:00.000Z` (fractional seconds allowed). */
export const Timestamp = z.iso.datetime();

/** WGS84 coordinate as an object, never a bare array (07 §2). */
const latLonShape = {
  lat: z.number().min(-90).max(90),
  lon: z.number().min(-180).max(180),
};
export const LatLon = z.object(latLonShape).meta({ id: 'LatLon' });
/**
 * Nullable coordinate. Inline (no component id) on purpose: zod-to-openapi 9.1 would otherwise mark the shared
 * `LatLon` component itself as nullable. Use this, never `LatLon.nullable()`.
 */
export const NullableLatLon = z.object(latLonShape).nullable();
export type LatLon = z.infer<typeof LatLon>;

/** Coordinate with an optional accuracy radius in metres (request side). */
export const LatLonWithAccuracy = LatLon.extend({
  accuracyM: z.number().min(0).optional(),
}).meta({ id: 'LatLonWithAccuracy' });
export type LatLonWithAccuracy = z.infer<typeof LatLonWithAccuracy>;

/** One schema-validation error inside a problem response. */
export const ProblemFieldError = z.object({
  /** JSON pointer into the request, e.g. `/body/displayHandle` or `/query/bbox`. */
  pointer: z.string(),
  message: z.string(),
}).meta({ id: 'ProblemFieldError' });
export type ProblemFieldError = z.infer<typeof ProblemFieldError>;

/**
 * RFC 9457 Problem Details (`application/problem+json`) plus AccessLens fields (07 §6).
 * `code` is a plain string so clients keep working when new codes are added; known values are in PROBLEM_CODES.
 */
export const ProblemDetails = z.object({
  type: z.string(),
  title: z.string(),
  status: z.number().int(),
  code: z.string(),
  retryable: z.boolean(),
  requestId: z.string(),
  detail: z.string().optional(),
  instance: z.string().optional(),
  errors: z.array(ProblemFieldError).optional(),
}).meta({ id: 'ProblemDetails' });
export type ProblemDetails = z.infer<typeof ProblemDetails>;

export const PROBLEM_TYPE_PREFIX = 'urn:accesslens:problem:';
export const PROBLEM_CONTENT_TYPE = 'application/problem+json';
