/**
 * @accesslens/engine — pure, deterministic suitability engine (08 AccessDNA).
 * No I/O, no framework dependencies, never reads the clock: `asOf` is an input.
 */
import { CATALOG_VERSION } from './catalog.js';

/** Version of this engine implementation; echoed in suitability results (08 §11). */
export const ENGINE_VERSION = '1.0.0';

export { CATALOG_VERSION };

export interface EngineInfo {
  engineVersion: string;
  catalogVersion: string;
}

export function engineInfo(): EngineInfo {
  return { engineVersion: ENGINE_VERSION, catalogVersion: CATALOG_VERSION };
}

export * from './types.js';
export * from './catalog.js';
export { evaluate, overallStatus, coverage, preferenceMatch } from './evaluate.js';
export { describeFacts, evidenceSummary, type GeneralFact } from './facts.js';
export {
  ACCEPTED_MEASUREMENT_METHODS,
  ELIGIBLE_ORIGINS,
  ELIGIBLE_REVIEW_STATES,
  PLACE_BUCKET,
  defaultUncertainty,
  freshUntil,
  isBaseEligible,
  tierOf,
} from './resolve.js';
export {
  planRoute,
  routeConstraints,
  edgeBucket,
  onConnection,
  ROUTE_ENGINE_VERSION,
  ROUTE_REPORT_CATEGORIES,
  ROUTE_FACTORS,
  ROUTE_REASONS,
  ROUTE_UNKNOWN_DETAILS,
  type RouteGraphInput,
  type RouteNode,
  type RouteEdge,
  type RouteReportInput,
  type RouteQuery,
  type RouteResult,
  type RoutePlan,
  type RouteStep,
  type RouteAssessment,
  type RouteStatus,
  type AppliedConstraint,
  type RouteReportCategory,
} from './route.js';
