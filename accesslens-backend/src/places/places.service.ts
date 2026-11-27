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
  type PlaceList,
  type PlaceStatus,
  parseBbox,
} from '@accesslens/contracts';
import { ProblemException } from '../common/problem/problem.js';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { type CheckpointRow, PlacesRepository } from './places.repository.js';

/** Zeros until observations exist (contract D8; Phase 02 fills these). */
const NO_EVIDENCE: PlaceEvidenceSummary = { publishedObservations: 0, checkpointsWithEvidence: 0, lastObservedAt: null };

@Injectable()
export class PlacesService {
  constructor(
    private readonly repo: PlacesRepository,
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
    return {
      items: rows.slice(0, limit).map((r) => ({
        id: r.id,
        name: r.name,
        category: r.category as PlaceCategory,
        location: { lat: r.lat, lon: r.lon },
        evidence: NO_EVIDENCE,
        hasTour: false,
        isFixture: r.is_fixture,
      })),
      truncated: rows.length > limit,
    };
  }

  async detail(placeId: string): Promise<PlaceDetail> {
    const place = await this.repo.findById(placeId, this.includeFixtures);
    if (!place) throw new ProblemException('not_found', 'No such place.');
    const [floors, checkpoints] = await Promise.all([this.repo.floorsOf(placeId), this.repo.checkpointsOf(placeId)]);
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
      evidence: NO_EVIDENCE,
      hasTour: false,
      lastUpdatedAt: place.updated_at.toISOString(),
      isFixture: place.is_fixture,
    };
  }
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
