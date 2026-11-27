/**
 * POST /v1/places (P02-T19, ADR-021): a contributor creates a place at capture time from the
 * phone's location fix (gps_capture with its accuracy, or map_pin after adjusting it on a map),
 * a name and a category they type, and optionally an Apple Place ID as a reference.
 * Places within 75 m are returned as `409 possible_duplicate` candidates unless the contributor
 * has seen them and sends `confirmNotDuplicate: true`.
 */
import { Injectable } from '@nestjs/common';
import {
  type CreatePlaceRequest,
  type DuplicateCandidate,
  DUPLICATE_RADIUS_M,
  type PlaceCategory,
  type PlaceDetail,
} from '@accesslens/contracts';
import type { AuthUser } from '../auth/auth-user.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException } from '../common/problem/problem.js';
import { PUBLISHER_ROLES } from '../observations/observations.service.js';
import { PlacesWriteRepository } from './places-write.repository.js';
import { PlacesService } from './places.service.js';

@Injectable()
export class PlacesWriteService {
  constructor(
    private readonly repo: PlacesWriteRepository,
    private readonly places: PlacesService,
  ) {}

  async create(user: AuthUser, body: CreatePlaceRequest): Promise<PlaceDetail> {
    if (!PUBLISHER_ROLES.includes(user.role)) {
      throw new ProblemException('forbidden', 'Only contributors can add places. Redeem an invite code first.');
    }
    const { lat, lon } = body.location;
    if (body.externalRef) {
      const existing = await this.repo.placeForExternalRef(body.externalRef.provider, body.externalRef.id);
      if (existing) {
        const hit = await this.repo.candidate(existing, lat, lon);
        throw new ProblemException('possible_duplicate', 'This map place is already in AccessLens.', {
          candidates: hit ? [toCandidate(hit)] : [],
        });
      }
    }
    if (!body.confirmNotDuplicate) {
      const near = await this.repo.nearby(lat, lon, DUPLICATE_RADIUS_M, this.places.includeFixtures);
      if (near.length > 0) {
        throw new ProblemException('possible_duplicate', `There are places within ${DUPLICATE_RADIUS_M} m.`, {
          candidates: near.map(toCandidate),
        });
      }
    }
    const id = uuidv7();
    await this.repo.insert({
      id,
      name: body.name,
      category: body.category,
      lat,
      lon,
      accuracyM: body.location.accuracyM ?? null,
      source: body.location.source,
      addressText: body.addressText ?? null,
      createdBy: user.id,
      externalRef: body.externalRef ?? null,
    });
    return this.places.detail(id);
  }
}

function toCandidate(r: { id: string; name: string; category: string; lat: number; lon: number; distance_m: number }): DuplicateCandidate {
  return {
    id: r.id,
    name: r.name,
    category: r.category as PlaceCategory,
    location: { lat: r.lat, lon: r.lon },
    distanceM: Math.round(r.distance_m * 10) / 10,
  };
}
