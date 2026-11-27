/**
 * Suitability contract (07 §4.4, 08 §3 and §9). Added in Phase 03 (additive to v0).
 * Profiles are request bodies only: the server never stores or logs them (ADR-014).
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';

export const REQUIREMENT_IDS = ['R01', 'R02', 'R03', 'R04', 'R05', 'R06', 'R07', 'R08', 'R09', 'R10', 'R11', 'R12', 'R13', 'R14'] as const;
export const RequirementId = z.enum(REQUIREMENT_IDS).meta({ id: 'RequirementId' });
export type RequirementId = z.infer<typeof RequirementId>;

export const IMPORTANCES = ['critical', 'important', 'preferred', 'off'] as const;
export const Importance = z.enum(IMPORTANCES).meta({ id: 'Importance' });
export type Importance = z.infer<typeof Importance>;

export const ACTIVE_IMPORTANCES = ['critical', 'important', 'preferred'] as const;
export const ActiveImportance = z.enum(ACTIVE_IMPORTANCES).meta({ id: 'ActiveImportance' });

export const REQUIREMENT_STATES = ['satisfied', 'not_satisfied', 'unknown', 'conflicting', 'not_applicable'] as const;
export const RequirementState = z.enum(REQUIREMENT_STATES).meta({ id: 'RequirementState' });
export type RequirementState = z.infer<typeof RequirementState>;

export const SUITABILITY_STATUSES = [
  'MEETS_MUST_HAVES',
  'MEETS_MUST_HAVES_WITH_GAPS',
  'CANNOT_CONFIRM',
  'BARRIER',
  'NO_MUST_HAVES_SET',
  'NO_DATA',
] as const;
export const SuitabilityStatus = z.enum(SUITABILITY_STATUSES).meta({ id: 'SuitabilityStatus' });
export type SuitabilityStatus = z.infer<typeof SuitabilityStatus>;

/** 08 §7.3. */
export const REASON_CODES = [
  'STEP_FREE_ROUTE', 'STEPS_WITHIN_LIMIT', 'HANDRAIL_OK', 'MEASURED_WITHIN_LIMIT', 'DOOR_OPERATION_ACCEPTED',
  'ELEVATOR_IN_SERVICE', 'FACILITY_CONFIRMED', 'ROUTE_RECENTLY_CHECKED', 'SURFACE_CONFIRMED',
  'STEPS_EXCEED_LIMIT', 'HANDRAIL_MISSING', 'HANDRAIL_ONE_SIDE_ONLY', 'RAMP_TOO_STEEP', 'WIDTH_BELOW_MINIMUM',
  'DOOR_OPERATION_NOT_ACCEPTED', 'ELEVATOR_OUT_OF_SERVICE', 'ELEVATOR_ABSENT', 'FACILITY_CONFIRMED_ABSENT',
  'OBSTRUCTION_REPORTED', 'SURFACE_ISSUE_REPORTED',
  'NO_EVIDENCE', 'NO_MEASUREMENT', 'MEASUREMENT_BORDERLINE', 'METHOD_NOT_ACCEPTED', 'EVIDENCE_STALE',
  'PARTIAL_ROUTE_COVERAGE', 'NO_ROUTE_DATA', 'DEPENDS_ON_UNKNOWN', 'NO_RECENT_CHECK', 'PARAMETER_MISSING',
  'CONFLICTING_EVIDENCE', 'CONFLICTING_MEASUREMENTS',
  'NO_STEPS_ON_ROUTE', 'NO_RAMP_ON_ROUTE', 'SINGLE_LEVEL', 'NO_DOOR', 'DEPENDS_ON_ABSENT_FACILITY', 'NO_INDOOR_ROUTE',
] as const;
export const ReasonCode = z.enum(REASON_CODES).meta({ id: 'ReasonCode' });
export type ReasonCode = z.infer<typeof ReasonCode>;

export const NOTE_CODES = ['LOWER_TIER_DISAGREEMENT', 'SUPERSEDED_BY_NEWER_REPORT', 'DESIGNATED_NOT_MEASURED', 'VENUE_DECLARED_ONLY'] as const;
export const NoteCode = z.enum(NOTE_CODES).meta({ id: 'NoteCode' });
export type NoteCode = z.infer<typeof NoteCode>;

/** Door operations a profile can accept; `no_door` = open archway (08 §3). */
export const PROFILE_DOOR_OPERATIONS = [
  'automatic_sliding', 'automatic_swing', 'powered_button', 'manual_swing', 'manual_sliding', 'revolving', 'no_door',
] as const;
export const ProfileDoorOperation = z.enum(PROFILE_DOOR_OPERATIONS).meta({ id: 'ProfileDoorOperation' });

export const PROFILE_PARAMETER_KEYS = ['maxSteps', 'aidClearWidthCm', 'maxRampSlopePercent', 'handrailSides', 'acceptedEntryDoorOperations', 'turningDiameterCm'] as const;
export const ProfileParameterKey = z.enum(PROFILE_PARAMETER_KEYS).meta({ id: 'ProfileParameterKey' });

// ── Profile (request body only) ──────────────────────────────────────────────

/** `null` (or absent) parameters make their dependent requirements inactive (08 §3). */
export const ProfileParameters = z
  .object({
    maxSteps: z.number().int().min(0).max(50).nullable().optional(),
    aidClearWidthCm: z.number().min(1).max(300).nullable().optional(),
    maxRampSlopePercent: z.number().min(0.1).max(100).nullable().optional(),
    handrailSides: z.enum(['any', 'both']).nullable().optional(),
    acceptedEntryDoorOperations: z.array(ProfileDoorOperation).max(PROFILE_DOOR_OPERATIONS.length).nullable().optional(),
    turningDiameterCm: z.number().min(1).max(500).nullable().optional(),
  })
  .strict()
  .meta({ id: 'ProfileParameters' });
export type ProfileParameters = z.infer<typeof ProfileParameters>;

/** One optional importance per requirement; missing = `off`. An object (not a map) so clients get typed fields. */
export const ProfileSettings = z
  .object(Object.fromEntries(REQUIREMENT_IDS.map((id) => [id, Importance.optional()])) as Record<RequirementId, z.ZodOptional<typeof Importance>>)
  .strict()
  .meta({ id: 'ProfileSettings' });
export type ProfileSettings = z.infer<typeof ProfileSettings>;

export const NeedsProfile = z
  .object({
    schemaVersion: z.literal('1.0').optional(),
    /** Must equal the server's current catalog version (`GET /v1/catalog`). */
    catalogVersion: z.string().min(1).max(32),
    /** Shown only as "based on: … template"; never used in evaluation or analytics. */
    templateKey: z.string().max(64).nullable().optional(),
    parameters: ProfileParameters,
    settings: ProfileSettings,
  })
  .strict()
  .meta({ id: 'NeedsProfile' });
export type NeedsProfile = z.infer<typeof NeedsProfile>;

// ── POST /v1/suitability/evaluate ────────────────────────────────────────────

export const SUITABILITY_MAX_PLACES = 50;

export const EvaluateSuitabilityRequest = z
  .object({
    placeIds: z.array(Uuid).min(1).max(SUITABILITY_MAX_PLACES),
    profile: NeedsProfile,
    /** Defaults to the request time; echoed in each result. */
    asOf: Timestamp.optional(),
  })
  .strict()
  .meta({ id: 'EvaluateSuitabilityRequest' });
export type EvaluateSuitabilityRequest = z.infer<typeof EvaluateSuitabilityRequest>;

const FactScalar = z.union([z.string(), z.number(), z.boolean()]);

export const SuitabilityFact = z.object({
  key: z.string(),
  value: FactScalar.nullable(),
  /** 4 professionally verified · 3 community corroborated · 2 contributor confirmed or venue declared. */
  tier: z.number().int().min(0).max(4).nullable(),
}).meta({ id: 'SuitabilityFact' });

export const SuitabilityEvidence = z.object({
  observationId: Uuid,
  measurementId: Uuid.nullable(),
  observedAt: Timestamp,
  tier: z.number().int().min(0).max(4),
}).meta({ id: 'SuitabilityEvidence' });

export const SuitabilityMessage = z.object({
  /** `<requirementId>.<reason>`; clients render localized text from string catalogs. */
  key: z.string(),
  args: z.record(z.string(), z.union([z.string(), z.number()])),
}).meta({ id: 'SuitabilityMessage' });

export const RequirementResult = z.object({
  requirementId: RequirementId,
  importance: ActiveImportance,
  state: RequirementState,
  reason: ReasonCode,
  checkpointId: Uuid.nullable(),
  facts: z.array(SuitabilityFact),
  evidence: z.array(SuitabilityEvidence),
  notes: z.array(NoteCode),
  message: SuitabilityMessage,
}).meta({ id: 'RequirementResult' });
export type RequirementResult = z.infer<typeof RequirementResult>;

export const SuitabilityCoverage = z.object({
  known: z.number().int().min(0),
  applicable: z.number().int().min(0),
  /** Weighted share (critical 3, important 2, preferred 1); `null` when nothing is applicable. Secondary to the counts. */
  weighted: z.number().min(0).max(1).nullable(),
}).meta({ id: 'SuitabilityCoverage' });

export const SuitabilityResult = z.object({
  placeId: Uuid,
  isFixture: z.boolean(),
  status: SuitabilityStatus,
  engineVersion: z.string(),
  catalogVersion: z.string(),
  asOf: Timestamp,
  chosenEntrance: z.object({ checkpointId: Uuid, name: z.string() }).nullable(),
  coverage: SuitabilityCoverage,
  /** Sorted critical → preferred, worst state first: the first non-satisfied line is the lead reason. */
  results: z.array(RequirementResult),
  otherEntrances: z.array(z.object({ checkpointId: Uuid, name: z.string(), failing: z.array(RequirementId) })),
  /** Requirements turned on whose parameter is missing; treated as off until the user fills it in. */
  inactiveRequirements: z.array(z.object({
    requirementId: RequirementId,
    importance: ActiveImportance,
    reason: z.literal('PARAMETER_MISSING'),
    parameter: ProfileParameterKey,
  })),
}).meta({ id: 'SuitabilityResult' });
export type SuitabilityResult = z.infer<typeof SuitabilityResult>;

export const EvaluateSuitabilityResponse = z.object({
  results: z.array(SuitabilityResult),
  /** Requested ids that are not visible places (unknown, hidden, or a fixture in production). */
  notFound: z.array(Uuid),
}).meta({ id: 'EvaluateSuitabilityResponse' });
export type EvaluateSuitabilityResponse = z.infer<typeof EvaluateSuitabilityResponse>;

/** Compact result for map pins and lists (`POST /v1/places/query`). */
export const SuitabilitySummary = z.object({
  status: SuitabilityStatus,
  coverage: z.object({ known: z.number().int().min(0), applicable: z.number().int().min(0) }),
  /** The most important line (first non-satisfied, else first); `null` when there are no results. */
  lead: z.object({ requirementId: RequirementId, state: RequirementState, reason: ReasonCode }).nullable(),
}).meta({ id: 'SuitabilitySummary' });
export type SuitabilitySummary = z.infer<typeof SuitabilitySummary>;
