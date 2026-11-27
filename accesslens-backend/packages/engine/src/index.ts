/**
 * @accesslens/engine — pure suitability engine (08). Skeleton only in Phase 01; logic arrives in Phase 03.
 * No I/O, no framework dependencies.
 */

/** Version of this engine implementation; echoed in suitability results. */
export const ENGINE_VERSION = '0.0.0';

/** Requirement catalog version the engine targets (08, 07 §4.2). */
export const CATALOG_VERSION = '2026.11-1';

/** Placeholder for the suitability status codes defined in 08 §7 (filled in Phase 03). */
export type SuitabilityStatus = string;

/** Placeholder result shape; the real contract is 08 §9. */
export interface EngineInfo {
  engineVersion: string;
  catalogVersion: string;
}

export function engineInfo(): EngineInfo {
  return { engineVersion: ENGINE_VERSION, catalogVersion: CATALOG_VERSION };
}
