/**
 * Contract profile → engine profile. Profiles are request bodies only (ADR-014): this module never
 * logs, stores or forwards them. Keep it free of logging calls.
 */
import type { NeedsProfile, RequirementResult, SuitabilityResult as ContractResult, SuitabilitySummary } from '@accesslens/contracts';
import { CATALOG_VERSION, type Profile, type SuitabilityResult } from '@accesslens/engine';
import { ValidationProblemException } from '../common/problem/problem.js';

/** Rejects profiles written against another catalog version (clients refresh `GET /v1/catalog`). */
export function toEngineProfile(profile: NeedsProfile, pointer: string): Profile {
  if (profile.catalogVersion !== CATALOG_VERSION) {
    throw new ValidationProblemException([
      { pointer: `${pointer}/catalogVersion`, message: `Unsupported catalog version; the server uses ${CATALOG_VERSION}` },
    ]);
  }
  return {
    schemaVersion: profile.schemaVersion,
    catalogVersion: profile.catalogVersion,
    templateKey: profile.templateKey ?? null,
    parameters: { ...profile.parameters },
    settings: { ...profile.settings },
  };
}

/** The engine result already has the contract shape; this narrows the types. */
export function toContractResult(r: SuitabilityResult): ContractResult {
  return r as unknown as ContractResult;
}

/** Map-pin summary: status, coverage counts and the lead line (first non-satisfied, else first). */
export function toSummary(r: SuitabilityResult): SuitabilitySummary {
  const lead = r.results.find((x) => x.state !== 'satisfied' && x.state !== 'not_applicable') ?? r.results[0] ?? null;
  return {
    status: r.status,
    coverage: { known: r.coverage.known, applicable: r.coverage.applicable },
    lead: lead ? { requirementId: lead.requirementId, state: lead.state, reason: lead.reason as RequirementResult['reason'] } : null,
  };
}
