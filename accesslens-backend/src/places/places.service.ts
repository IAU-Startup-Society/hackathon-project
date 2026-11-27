import { Inject, Injectable } from '@nestjs/common';
import {
  type Checkpoint,
  type CheckpointStatus,
  type CheckpointType,
  type ListPlacesQuery,
  type LocationSource,
  PLACES_LIST_DEFAULT_LIMIT,
  type PlaceCategory,
  type PlaceDetail,
  type PlaceEvidenceSummary,
  type PlaceFact,
  type PlaceList,
  type PlaceStatus,
  type PlaceSummary,
  type SearchPlacesQuery,
  parseBbox,
} from '@accesslens/contracts';
import { describeFacts, evidenceSummary } from '@accesslens/engine';
import { ProblemException } from '../common/problem/problem.js';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { type LoadedFacts, PlaceFactsRepository } from './place-facts.repository.js';
import { type CheckpointRow, type PlaceRow, PlacesRepository } from './places.repository.js';

const PLACES_SEARCH_DEFAULT_LIMIT = 20;

@Injectable()
export class PlacesService {
  constructor(
    private readonly repo: PlacesRepository,
    private readonly facts: PlaceFactsRepository,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  /** Fixture rows are never served in production (06 §5). */
  get includeFixtures(): boolean {
    return this.config.APP_ENV !== 'production';
  }

  async list(query: ListPlacesQuery): Promise<PlaceList> {
    const parsed = parseBbox(query.bbox);
    if (!parsed.ok) throw new ProblemException('validation_failed', parsed.message); // already checked by the schema
    const limit = query.limit ?? PLACES_LIST_DEFAULT_LIMIT;
    const rows = await this.repo.findInBbox(parsed.bbox, {
      category: query.category,
      limit,
      includeFixtures: this.includeFixtures,
    });
    const shown = rows.slice(0, limit);
    return { items: await this.summaries(shown, new Date()), truncated: rows.length > limit };
  }

  async search(query: SearchPlacesQuery): Promise<PlaceList> {
    const limit = query.limit ?? PLACES_SEARCH_DEFAULT_LIMIT;
    const near = query.near ? (([lat, lon]) => ({ lat: lat!, lon: lon! }))(query.near.split(',').map(Number)) : undefined;
    const rows = await this.repo.search(query.q, { near, limit: limit + 1, includeFixtures: this.includeFixtures });
    return { items: await this.summaries(rows.slice(0, limit), new Date()), truncated: rows.length > limit };
  }

  /** Engine facts for visible places, keyed by id (used by suitability as well). */
  loadFacts(rows: readonly PlaceRow[]): Promise<Map<string, LoadedFacts>> {
    return this.facts.load(new Map(rows.map((r) => [r.id, r.is_fixture])), this.includeFixtures);
  }

  async summaries(rows: readonly PlaceRow[], asOf: Date): Promise<PlaceSummary[]> {
    const [loaded, tours] = await Promise.all([
      this.loadFacts(rows),
      this.repo.withPublishedTour(rows.map((r) => r.id), this.includeFixtures),
    ]);
    return rows.map((r) => toSummary(r, evidenceOf(loaded.get(r.id), asOf), tours.has(r.id)));
  }

  async detail(placeId: string): Promise<PlaceDetail> {
    const place = await this.repo.findById(placeId, this.includeFixtures);
    if (!place) throw new ProblemException('not_found', 'No such place.');
    const asOf = new Date();
    const [floors, checkpoints, loaded, tours] = await Promise.all([
      this.repo.floorsOf(placeId),
      this.repo.checkpointsOf(placeId),
      this.loadFacts([place]),
      this.repo.withPublishedTour([placeId], this.includeFixtures),
    ]);
    const facts = loaded.get(placeId);
    const general = facts ? describeFacts(facts.facts, asOf.toISOString()) : [];
    const summary = evidenceSummary(general);
    return {
      id: place.id,
      name: place.name,
      category: place.category as PlaceCategory,
      location: {
        lat: place.lat,
        lon: place.lon,
        accuracyM: place.location_accuracy_m,
        source: place.location_source as LocationSource,
      },
      addressText: place.address_text,
      status: place.status as PlaceStatus,
      floors: floors.map((f) => ({ id: f.id, levelIndex: f.level_index, label: f.label })),
      checkpoints: checkpoints.map(toCheckpoint),
      evidence: evidenceOf(facts, asOf),
      hasTour: tours.has(placeId),
      lastUpdatedAt: place.updated_at.toISOString(),
      isFixture: place.is_fixture,
      facts: general.map(
        (f): PlaceFact => ({
          checkpointId: f.checkpointId,
          key: f.key,
          featureType: f.featureType,
          state: f.state,
          value: f.value,
          unit: f.unit,
          uncertainty: f.uncertainty,
          tier: f.tier,
          lastObservedAt: f.lastObservedAt,
          observationIds: f.observationIds,
          notes: f.notes,
        }),
      ),
      sources: {
        communityObservations: summary.observations - summary.venueDeclared,
        venueDeclaredObservations: summary.venueDeclared,
        fromFixture: facts?.fromFixture ?? false,
      },
      factsAsOf: asOf.toISOString(),
    };
  }
}

/** Counts of eligible evidence behind the facts (zero for places without published observations). */
function evidenceOf(loaded: LoadedFacts | undefined, asOf: Date): PlaceEvidenceSummary {
  if (!loaded) return { publishedObservations: 0, checkpointsWithEvidence: 0, lastObservedAt: null };
  const s = evidenceSummary(describeFacts(loaded.facts, asOf.toISOString()));
  return { publishedObservations: s.observations, checkpointsWithEvidence: s.checkpoints, lastObservedAt: s.lastObservedAt ? new Date(s.lastObservedAt).toISOString() : null };
}

export function toSummary(r: PlaceRow, evidence: PlaceEvidenceSummary, hasTour: boolean): PlaceSummary {
  return {
    id: r.id,
    name: r.name,
    category: r.category as PlaceCategory,
    location: { lat: r.lat, lon: r.lon },
    evidence,
    hasTour,
    isFixture: r.is_fixture,
  };
}

function toCheckpoint(r: CheckpointRow): Checkpoint {
  return {
    id: r.id,
    placeId: r.place_id,
    type: r.type as CheckpointType,
    name: r.name,
    floorId: r.floor_id,
    isPrimaryEntrance: r.is_primary_entrance,
    onMainRoute: r.on_main_route,
    location: r.lat !== null && r.lon !== null ? { lat: r.lat, lon: r.lon } : null,
    locationAccuracyM: r.location_accuracy_m,
    status: r.status as CheckpointStatus,
    isFixture: r.is_fixture,
  };
}
