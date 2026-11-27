/**
 * Engine input and output types (08 §3, §6, §7, §9). Pure data: no framework types, no I/O.
 * All timestamps are RFC 3339 strings; the engine never reads the system clock (08 §6.5).
 */

export const REQUIREMENT_IDS = [
  'R01', 'R02', 'R03', 'R04', 'R05', 'R06', 'R07', 'R08', 'R09', 'R10', 'R11', 'R12', 'R13', 'R14',
] as const;
export type RequirementId = (typeof REQUIREMENT_IDS)[number];

export const IMPORTANCES = ['critical', 'important', 'preferred', 'off'] as const;
export type Importance = (typeof IMPORTANCES)[number];
export type ActiveImportance = Exclude<Importance, 'off'>;

export const REQUIREMENT_STATES = ['satisfied', 'not_satisfied', 'unknown', 'conflicting', 'not_applicable'] as const;
export type RequirementState = (typeof REQUIREMENT_STATES)[number];

export const SUITABILITY_STATUSES = [
  'MEETS_MUST_HAVES',
  'MEETS_MUST_HAVES_WITH_GAPS',
  'CANNOT_CONFIRM',
  'BARRIER',
  'NO_MUST_HAVES_SET',
  'NO_DATA',
] as const;
export type SuitabilityStatus = (typeof SUITABILITY_STATUSES)[number];

export const SCOPES = ['entrance', 'route', 'facility', 'place'] as const;
export type Scope = (typeof SCOPES)[number];

/** 08 §7.3 — reason codes by group. */
export const SATISFIED_REASONS = [
  'STEP_FREE_ROUTE', 'STEPS_WITHIN_LIMIT', 'HANDRAIL_OK', 'MEASURED_WITHIN_LIMIT', 'DOOR_OPERATION_ACCEPTED',
  'ELEVATOR_IN_SERVICE', 'FACILITY_CONFIRMED', 'ROUTE_RECENTLY_CHECKED', 'SURFACE_CONFIRMED',
] as const;
export const NOT_SATISFIED_REASONS = [
  'STEPS_EXCEED_LIMIT', 'HANDRAIL_MISSING', 'HANDRAIL_ONE_SIDE_ONLY', 'RAMP_TOO_STEEP', 'WIDTH_BELOW_MINIMUM',
  'DOOR_OPERATION_NOT_ACCEPTED', 'ELEVATOR_OUT_OF_SERVICE', 'ELEVATOR_ABSENT', 'FACILITY_CONFIRMED_ABSENT',
  'OBSTRUCTION_REPORTED', 'SURFACE_ISSUE_REPORTED',
] as const;
export const UNKNOWN_REASONS = [
  'NO_EVIDENCE', 'NO_MEASUREMENT', 'MEASUREMENT_BORDERLINE', 'METHOD_NOT_ACCEPTED', 'EVIDENCE_STALE',
  'PARTIAL_ROUTE_COVERAGE', 'NO_ROUTE_DATA', 'DEPENDS_ON_UNKNOWN', 'NO_RECENT_CHECK', 'PARAMETER_MISSING',
] as const;
export const CONFLICTING_REASONS = ['CONFLICTING_EVIDENCE', 'CONFLICTING_MEASUREMENTS'] as const;
export const NOT_APPLICABLE_REASONS = [
  'NO_STEPS_ON_ROUTE', 'NO_RAMP_ON_ROUTE', 'SINGLE_LEVEL', 'NO_DOOR', 'DEPENDS_ON_ABSENT_FACILITY', 'NO_INDOOR_ROUTE',
] as const;
export const NOTE_CODES = [
  'LOWER_TIER_DISAGREEMENT', 'SUPERSEDED_BY_NEWER_REPORT', 'DESIGNATED_NOT_MEASURED', 'VENUE_DECLARED_ONLY',
] as const;
export const REASON_CODES = [
  ...SATISFIED_REASONS, ...NOT_SATISFIED_REASONS, ...UNKNOWN_REASONS, ...CONFLICTING_REASONS, ...NOT_APPLICABLE_REASONS,
] as const;
export type ReasonCode = (typeof REASON_CODES)[number];
export type NoteCode = (typeof NOTE_CODES)[number];

/** Door operations a profile can accept. `no_door` = open archway (08 §3); `unclear` is never a fact. */
export const PROFILE_DOOR_OPERATIONS = [
  'automatic_sliding', 'automatic_swing', 'powered_button', 'manual_swing', 'manual_sliding', 'revolving', 'no_door',
] as const;
export type ProfileDoorOperation = (typeof PROFILE_DOOR_OPERATIONS)[number];

// ── Profile (08 §3) ──────────────────────────────────────────────────────────

export interface ProfileParameters {
  maxSteps?: number | null;
  aidClearWidthCm?: number | null;
  maxRampSlopePercent?: number | null;
  handrailSides?: 'any' | 'both' | null;
  acceptedEntryDoorOperations?: readonly string[] | null;
  turningDiameterCm?: number | null;
}
export type ParameterKey = keyof ProfileParameters;

export interface Profile {
  schemaVersion?: string;
  catalogVersion: string;
  /** Shown only as "based on: … template"; never used in evaluation. */
  templateKey?: string | null;
  parameters: ProfileParameters;
  /** Requirements missing from `settings` are `off`. */
  settings: Partial<Record<RequirementId, Importance>>;
}

// ── Place facts input (08 §6; rows of 06 §4.3, §4.6) ─────────────────────────

/** 4 professionally verified · 3 community corroborated · 2 contributor confirmed / venue declared (08 §6.2). */
export type EvidenceTier = 0 | 1 | 2 | 3 | 4;

export interface EngineCheckpoint {
  id: string;
  type: string;
  name: string;
  isPrimaryEntrance: boolean;
  onMainRoute: boolean;
}

export interface EngineMeasurement {
  id: string;
  quantity: string;
  value: number;
  unit: string;
  method: string;
  /** ± in the measurement's unit; `null` = method default (08 §6.4). */
  uncertainty: number | null;
  measuredAt: string;
}

export interface EngineVerification {
  id: string;
  verdict: 'confirm' | 'dispute' | 'outdated' | 'resolved';
  /** Tier of the verifier (2 contributor, 4 verifier role). */
  tier: EvidenceTier;
  createdAt: string;
}

export interface EngineObservation {
  id: string;
  /** `null` = place-level observation (e.g. `place_survey`). */
  checkpointId: string | null;
  featureType: string;
  attributes: Readonly<Record<string, unknown>>;
  origin: string;
  reviewState: string;
  /** DB `observations.visibility` (contract name `publicationState`). */
  publicationState: string;
  temporalClass: string;
  verificationLevel: string;
  observedAt: string;
  validUntil: string | null;
  supersededBy: string | null;
  measurements: readonly EngineMeasurement[];
  verifications: readonly EngineVerification[];
}

export interface PlaceFacts {
  placeId: string;
  isFixture: boolean;
  checkpoints: readonly EngineCheckpoint[];
  observations: readonly EngineObservation[];
}

// ── Output (08 §9) ───────────────────────────────────────────────────────────

export type FactValue = string | number | boolean;

export interface FactRef {
  key: string;
  value: FactValue | null;
  tier: EvidenceTier | null;
}

export interface EvidenceRef {
  observationId: string;
  measurementId: string | null;
  observedAt: string;
  tier: EvidenceTier;
}

export interface RequirementResult {
  requirementId: RequirementId;
  importance: ActiveImportance;
  state: RequirementState;
  reason: ReasonCode;
  /** Where it applies; `null` for place-level results or when no checkpoint is involved. */
  checkpointId: string | null;
  facts: FactRef[];
  evidence: EvidenceRef[];
  notes: NoteCode[];
  message: { key: string; args: Record<string, string | number> };
}

export interface InactiveRequirement {
  requirementId: RequirementId;
  importance: ActiveImportance;
  reason: 'PARAMETER_MISSING';
  parameter: ParameterKey;
}

export interface SuitabilityResult {
  placeId: string;
  isFixture: boolean;
  status: SuitabilityStatus;
  engineVersion: string;
  catalogVersion: string;
  asOf: string;
  chosenEntrance: { checkpointId: string; name: string } | null;
  coverage: { known: number; applicable: number; weighted: number | null };
  /** Sorted: importance (critical → preferred), then severity, then requirement id. */
  results: RequirementResult[];
  otherEntrances: { checkpointId: string; name: string; failing: RequirementId[] }[];
  /** Requirements the user turned on whose parameter is missing; treated as off (08 §3). */
  inactiveRequirements: InactiveRequirement[];
}

export interface Versions {
  engineVersion: string;
  catalogVersion: string;
}
