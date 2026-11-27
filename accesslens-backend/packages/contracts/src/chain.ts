/**
 * Linear chain view (P05-T06, 08 §5 route scope): checkpoints of a place in breadth-first order
 * from the entrance, following `checkpoint_connections`. Additive to contract v0.
 * A connection only records that two spots are linked and how (`mode`); it is never evidence that
 * the link is usable for anyone (09 §6.4). Facts are the general place-detail facts of each
 * checkpoint — never personalised.
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';
import { ConnectionMode } from './capture.js';
import { Checkpoint, PlaceFact } from './places.js';

export const ChainCheckpoint = z.object({
  checkpoint: Checkpoint,
  /** Label of the checkpoint's floor (`null` when it has none). */
  floorLabel: z.string().nullable(),
  /** General facts about this checkpoint, same as `PlaceDetail.facts` filtered by `checkpointId`. */
  facts: z.array(PlaceFact),
}).meta({ id: 'ChainCheckpoint' });
export type ChainCheckpoint = z.infer<typeof ChainCheckpoint>;

export const ChainStep = ChainCheckpoint.extend({
  /** 1-based position in breadth-first order (1 = the start entrance). */
  position: z.number().int().min(1),
  /** How this checkpoint was reached; `null` for the start. Says nothing about usability. */
  via: z.object({
    connectionId: Uuid,
    /** The earlier step this one is linked from (not always the previous step in the list). */
    fromCheckpointId: Uuid,
    mode: ConnectionMode,
  }).nullable(),
}).meta({ id: 'ChainStep' });
export type ChainStep = z.infer<typeof ChainStep>;

export const CheckpointChain = z.object({
  placeId: Uuid,
  /** Primary entrance, else the first entrance; `null` when the place has no entrance checkpoint. */
  startCheckpointId: Uuid.nullable(),
  steps: z.array(ChainStep),
  /** Active checkpoints not linked to the start through any connection. */
  unreached: z.array(ChainCheckpoint),
  isFixture: z.boolean(),
  factsAsOf: Timestamp,
}).meta({ id: 'CheckpointChain' });
export type CheckpointChain = z.infer<typeof CheckpointChain>;
