import { Injectable } from '@nestjs/common';
import type { ChainCheckpoint, Checkpoint, CheckpointChain, ConnectionMode, PlaceFact } from '@accesslens/contracts';
import { PlacesService } from '../places/places.service.js';
import { breadthFirstChain } from './chain.js';
import { CheckpointsRepository } from './checkpoints.repository.js';

/** GET /v1/places/{placeId}/chain — reuses place detail (visibility, checkpoints, general facts). */
@Injectable()
export class ChainService {
  constructor(
    private readonly places: PlacesService,
    private readonly repo: CheckpointsRepository,
  ) {}

  async chain(placeId: string): Promise<CheckpointChain> {
    const detail = await this.places.detail(placeId); // 404 when missing, hidden or a fixture in production
    const connections = await this.repo.connectionsOf(placeId);
    // Place detail lists the primary entrance first, then other entrances.
    const start = detail.checkpoints.find((c) => c.type === 'entrance') ?? null;
    const { visits, unreached } = breadthFirstChain(
      detail.checkpoints.map((c) => c.id),
      connections.map((c) => ({
        id: c.id,
        fromCheckpointId: c.from_checkpoint_id,
        toCheckpointId: c.to_checkpoint_id,
        mode: c.mode,
        isBidirectional: c.is_bidirectional,
      })),
      start?.id ?? null,
    );
    const byId = new Map(detail.checkpoints.map((c) => [c.id, c]));
    const floorLabel = new Map(detail.floors.map((f) => [f.id, f.label]));
    const factsBy = new Map<string, PlaceFact[]>();
    for (const f of detail.facts ?? []) {
      if (f.checkpointId === null) continue;
      const list = factsBy.get(f.checkpointId);
      if (list) list.push(f);
      else factsBy.set(f.checkpointId, [f]);
    }
    const entry = (cp: Checkpoint): ChainCheckpoint => ({
      checkpoint: cp,
      floorLabel: cp.floorId ? (floorLabel.get(cp.floorId) ?? null) : null,
      facts: factsBy.get(cp.id) ?? [],
    });
    return {
      placeId,
      startCheckpointId: start?.id ?? null,
      steps: visits.map((v, i) => ({
        ...entry(byId.get(v.checkpointId)!),
        position: i + 1,
        via: v.via ? { ...v.via, mode: v.via.mode as ConnectionMode } : null,
      })),
      unreached: unreached.map((id) => entry(byId.get(id)!)),
      isFixture: detail.isFixture,
      factsAsOf: detail.factsAsOf ?? new Date().toISOString(),
    };
  }
}
