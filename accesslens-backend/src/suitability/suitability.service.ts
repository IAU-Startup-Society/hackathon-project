import { Injectable } from '@nestjs/common';
import {
  type EvaluateSuitabilityRequest,
  type EvaluateSuitabilityResponse,
  PLACES_LIST_DEFAULT_LIMIT,
  type QueryPlacesRequest,
  type QueryPlacesResponse,
} from '@accesslens/contracts';
import { CATALOG_VERSION, ENGINE_VERSION, evaluate } from '@accesslens/engine';
import { PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';
import { toContractResult, toEngineProfile, toSummary } from './profile.js';

const VERSIONS = { engineVersion: ENGINE_VERSION, catalogVersion: CATALOG_VERSION };

/**
 * Stateless evaluation (ADR-014): the profile lives only for the duration of the request.
 * Nothing here logs, caches or persists the profile or the personal results.
 */
@Injectable()
export class SuitabilityService {
  constructor(
    private readonly places: PlacesService,
    private readonly repo: PlacesRepository,
  ) {}

  async evaluate(body: EvaluateSuitabilityRequest): Promise<EvaluateSuitabilityResponse> {
    const profile = toEngineProfile(body.profile, '/body/profile');
    const asOf = body.asOf ?? new Date().toISOString();
    const ids = [...new Set(body.placeIds.map((id) => id.toLowerCase()))];
    const rows = await this.repo.findManyByIds(ids, this.places.includeFixtures);
    const loaded = await this.places.loadFacts(rows);
    const byId = new Map(rows.map((r) => [r.id, r]));
    return {
      results: ids.filter((id) => byId.has(id)).map((id) => toContractResult(evaluate(loaded.get(id)!.facts, profile, asOf, VERSIONS))),
      notFound: ids.filter((id) => !byId.has(id)),
    };
  }

  async query(body: QueryPlacesRequest): Promise<QueryPlacesResponse> {
    const profile = toEngineProfile(body.profile, '/body/profile');
    const asOf = body.asOf ?? new Date().toISOString();
    const limit = body.limit ?? PLACES_LIST_DEFAULT_LIMIT;
    const rows = await this.repo.findInBbox(body.area.bbox, {
      categories: body.categories,
      limit,
      includeFixtures: this.places.includeFixtures,
    });
    const shown = rows.slice(0, limit);
    const [summaries, loaded] = await Promise.all([this.places.summaries(shown, new Date(asOf)), this.places.loadFacts(shown)]);
    return {
      items: summaries.map((s) => ({ ...s, suitability: toSummary(evaluate(loaded.get(s.id)!.facts, profile, asOf, VERSIONS)) })),
      truncated: rows.length > limit,
      asOf: new Date(asOf).toISOString(),
      ...VERSIONS,
    };
  }
}
