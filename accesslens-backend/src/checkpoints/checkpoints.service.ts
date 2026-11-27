import { Injectable } from '@nestjs/common';
import type {
  Checkpoint,
  CheckpointConnection,
  CheckpointConnectionList,
  CheckpointList,
  CheckpointStatus,
  CheckpointType,
  ConnectionMode,
  CreateCheckpointRequest,
  CreateConnectionRequest,
} from '@accesslens/contracts';
import type { AuthUser } from '../auth/auth-user.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { type CheckpointRow, type PlaceRow, PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';
import { type ConnectionRow, CheckpointsRepository } from './checkpoints.repository.js';
import { requireContributor } from './contributor.js';

export function toCheckpoint(r: CheckpointRow): Checkpoint {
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

export function toConnection(r: ConnectionRow): CheckpointConnection {
  return {
    id: r.id,
    placeId: r.place_id,
    fromCheckpointId: r.from_checkpoint_id,
    toCheckpointId: r.to_checkpoint_id,
    mode: r.mode as ConnectionMode,
    isBidirectional: r.is_bidirectional,
    note: r.note,
    lengthM: r.length_m,
    lengthMethod: r.length_method as CheckpointConnection['lengthMethod'],
  };
}

const isUniqueViolation = (e: unknown, constraint: string) =>
  (e as { code?: string; constraint?: string }).code === '23505' && (e as { constraint?: string }).constraint === constraint;

@Injectable()
export class CheckpointsService {
  constructor(
    private readonly repo: CheckpointsRepository,
    private readonly placesRepo: PlacesRepository,
    private readonly places: PlacesService,
  ) {}

  /** A place clients may see (404 otherwise, no existence leak). */
  async visiblePlace(placeId: string): Promise<PlaceRow> {
    const place = await this.placesRepo.findById(placeId, this.places.includeFixtures);
    if (!place) throw new ProblemException('not_found', 'No such place.');
    return place;
  }

  /** A place new content can be added to: visible and active. */
  private async writablePlace(placeId: string): Promise<PlaceRow> {
    const place = await this.visiblePlace(placeId);
    if (place.status !== 'active') throw new ProblemException('conflict', 'The place is not active.');
    return place;
  }

  async list(placeId: string): Promise<CheckpointList> {
    await this.visiblePlace(placeId);
    return { items: (await this.placesRepo.checkpointsOf(placeId)).map(toCheckpoint) };
  }

  async create(user: AuthUser, placeId: string, body: CreateCheckpointRequest): Promise<Checkpoint> {
    requireContributor(user);
    const place = await this.writablePlace(placeId);
    const isPrimaryEntrance = body.isPrimaryEntrance ?? false;
    if (isPrimaryEntrance && body.type !== 'entrance') {
      throw new ValidationProblemException([
        { pointer: '/body/isPrimaryEntrance', message: 'only an entrance can be the primary entrance' },
      ]);
    }
    if (isPrimaryEntrance && (await this.repo.primaryEntranceExists(placeId))) {
      throw new ProblemException('conflict', 'This place already has a primary entrance.');
    }
    const floorId =
      body.floorLevelIndex === undefined || body.floorLevelIndex === null
        ? null
        : await this.repo.ensureFloor(placeId, body.floorLevelIndex, body.floorLabel ?? String(body.floorLevelIndex));
    try {
      const row = await this.repo.insertCheckpoint({
        placeId,
        floorId,
        type: body.type,
        name: body.name,
        isPrimaryEntrance,
        onMainRoute: body.onMainRoute ?? true,
        location: body.location
          ? { lat: body.location.lat, lon: body.location.lon, accuracyM: body.location.accuracyM ?? null }
          : null,
        // Content added to a fixture place is fixture content too (labelled in every client).
        isFixture: place.is_fixture,
        createdBy: user.id,
      });
      return toCheckpoint(row);
    } catch (e) {
      if (isUniqueViolation(e, 'one_primary_entrance')) {
        throw new ProblemException('conflict', 'This place already has a primary entrance.');
      }
      throw e;
    }
  }

  async listConnections(placeId: string): Promise<CheckpointConnectionList> {
    await this.visiblePlace(placeId);
    return { items: (await this.repo.connectionsOf(placeId)).map(toConnection) };
  }

  async createConnection(user: AuthUser, placeId: string, body: CreateConnectionRequest): Promise<CheckpointConnection> {
    requireContributor(user);
    await this.writablePlace(placeId);
    if (body.fromCheckpointId === body.toCheckpointId) {
      throw new ValidationProblemException([{ pointer: '/body/toCheckpointId', message: 'must differ from fromCheckpointId' }]);
    }
    if ((body.lengthM === undefined) !== (body.lengthMethod === undefined)) {
      throw new ValidationProblemException([{ pointer: '/body/lengthMethod', message: 'lengthM and lengthMethod go together' }]);
    }
    const found = await this.repo.activeCheckpointsIn(placeId, [body.fromCheckpointId, body.toCheckpointId]);
    if (found.length !== 2) throw new ProblemException('not_found', 'Both checkpoints must be active checkpoints of this place.');
    const row = await this.repo.insertConnection({
      placeId,
      fromCheckpointId: body.fromCheckpointId,
      toCheckpointId: body.toCheckpointId,
      mode: body.mode,
      isBidirectional: body.isBidirectional ?? true,
      note: body.note ?? null,
      lengthM: body.lengthM ?? null,
      lengthMethod: body.lengthMethod ?? null,
      createdBy: user.id,
    });
    if (!row) throw new ProblemException('conflict', 'This connection already exists.');
    return toConnection(row);
  }
}
