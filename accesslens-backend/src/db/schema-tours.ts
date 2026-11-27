/**
 * Phase 04 tables (AccessView + AccessCapture), created by the hand-written migration drizzle/0005_p04_tours.sql.
 * Normative DDL: docs/accesslens/06-data-model.md §4.3 (checkpoint_connections) and §4.8 (tours).
 * These definitions are for queries only — the migration is the source of truth for the DDL
 * (CHECK constraints live there; PARALLEL-WORK §4 forbids the non-custom `drizzle-kit generate`).
 */
import type { LocalizedText, TourAnchor } from '@accesslens/contracts';
import { type AnyPgColumn, boolean, integer, jsonb, pgTable, real, text, timestamp, uuid } from 'drizzle-orm/pg-core';
import { checkpoints, placeFloors, places, users } from './schema.js';
import { mediaAssets, observations } from './schema-lens.js';

const tstz = (name: string) => timestamp(name, { withTimezone: true, mode: 'date' });
const createdAt = () => tstz('created_at').notNull().defaultNow();

export const checkpointConnections = pgTable('checkpoint_connections', {
  id: uuid('id').primaryKey(),
  placeId: uuid('place_id')
    .notNull()
    .references(() => places.id, { onDelete: 'cascade' }),
  fromCheckpointId: uuid('from_checkpoint_id')
    .notNull()
    .references(() => checkpoints.id, { onDelete: 'cascade' }),
  toCheckpointId: uuid('to_checkpoint_id')
    .notNull()
    .references(() => checkpoints.id, { onDelete: 'cascade' }),
  mode: text('mode').notNull(),
  isBidirectional: boolean('is_bidirectional').notNull().default(true),
  note: text('note'),
  createdBy: uuid('created_by').references(() => users.id),
  createdAt: createdAt(),
});

export const tours = pgTable('tours', {
  id: uuid('id').primaryKey(),
  placeId: uuid('place_id')
    .notNull()
    .references(() => places.id, { onDelete: 'cascade' }),
  kind: text('kind').notNull(),
  /** Bilingual (deviation from 06: jsonb, not text). */
  title: jsonb('title').$type<LocalizedText>().notNull(),
  status: text('status').notNull().default('draft'),
  version: integer('version').notNull().default(1),
  startNodeId: uuid('start_node_id').references((): AnyPgColumn => tourNodes.id, { onDelete: 'set null' }),
  capturePermission: text('capture_permission').notNull(),
  isFixture: boolean('is_fixture').notNull().default(false),
  createdBy: uuid('created_by').references(() => users.id),
  publishedAt: tstz('published_at'),
  createdAt: createdAt(),
});

export const tourNodes = pgTable('tour_nodes', {
  id: uuid('id').primaryKey(),
  tourId: uuid('tour_id')
    .notNull()
    .references((): AnyPgColumn => tours.id, { onDelete: 'cascade' }),
  checkpointId: uuid('checkpoint_id').references(() => checkpoints.id),
  mediaAssetId: uuid('media_asset_id')
    .notNull()
    .references(() => mediaAssets.id),
  projection: text('projection').notNull(),
  initialYawDeg: real('initial_yaw_deg').notNull().default(0),
  initialPitchDeg: real('initial_pitch_deg').notNull().default(0),
  horizontalFovDeg: real('horizontal_fov_deg'),
  northOffsetDeg: real('north_offset_deg'),
  floorId: uuid('floor_id').references(() => placeFloors.id),
  caption: jsonb('caption').$type<LocalizedText>().notNull(),
  sortIndex: integer('sort_index').notNull(),
  createdAt: createdAt(),
});

export const tourLinks = pgTable('tour_links', {
  id: uuid('id').primaryKey(),
  tourId: uuid('tour_id')
    .notNull()
    .references(() => tours.id, { onDelete: 'cascade' }),
  fromNodeId: uuid('from_node_id')
    .notNull()
    .references(() => tourNodes.id, { onDelete: 'cascade' }),
  toNodeId: uuid('to_node_id')
    .notNull()
    .references(() => tourNodes.id, { onDelete: 'cascade' }),
  anchor: jsonb('anchor').$type<TourAnchor>().notNull(),
  label: jsonb('label').$type<LocalizedText>().notNull(),
  checkpointConnectionId: uuid('checkpoint_connection_id').references(() => checkpointConnections.id, {
    onDelete: 'set null',
  }),
  createdAt: createdAt(),
});

export const hotspots = pgTable('hotspots', {
  id: uuid('id').primaryKey(),
  nodeId: uuid('node_id')
    .notNull()
    .references(() => tourNodes.id, { onDelete: 'cascade' }),
  kind: text('kind').notNull(),
  observationId: uuid('observation_id').references(() => observations.id),
  anchor: jsonb('anchor').$type<TourAnchor>().notNull(),
  labelOverride: jsonb('label_override').$type<LocalizedText>(),
  createdBy: uuid('created_by').references(() => users.id),
  createdAt: createdAt(),
});
