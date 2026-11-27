/**
 * Phase 03 tables (measurements, verifications, reviews), created by the hand-written migration
 * drizzle/0007_p03_facts.sql. Normative DDL: docs/accesslens/06-data-model.md §4.6–4.7.
 * Query-only definitions: the migration is the source of truth (CHECKs live there; PARALLEL-WORK §4).
 */
import { date, jsonb, numeric, pgTable, text, timestamp, uuid } from 'drizzle-orm/pg-core';
import { mediaAssets, observations } from './schema-lens.js';
import { places, users } from './schema.js';

const tstz = (name: string) => timestamp(name, { withTimezone: true, mode: 'date' });
const createdAt = () => tstz('created_at').notNull().defaultNow();

export const measurements = pgTable('measurements', {
  id: uuid('id').primaryKey(),
  observationId: uuid('observation_id')
    .notNull()
    .references(() => observations.id, { onDelete: 'cascade' }),
  quantity: text('quantity').notNull(),
  value: numeric('value', { mode: 'number' }).notNull(),
  unit: text('unit').notNull(),
  method: text('method').notNull(),
  uncertainty: numeric('uncertainty', { mode: 'number' }),
  measuredAt: tstz('measured_at').notNull(),
  measuredBy: uuid('measured_by').references(() => users.id),
  deviceModel: text('device_model'),
  note: text('note'),
  createdAt: createdAt(),
});

export const verifications = pgTable('verifications', {
  id: uuid('id').primaryKey(),
  observationId: uuid('observation_id')
    .notNull()
    .references(() => observations.id, { onDelete: 'cascade' }),
  verifierId: uuid('verifier_id')
    .notNull()
    .references(() => users.id),
  verdict: text('verdict').notNull(),
  comment: text('comment'),
  evidenceMediaId: uuid('evidence_media_id').references(() => mediaAssets.id),
  createdAt: createdAt(),
});

export const reviews = pgTable('reviews', {
  id: uuid('id').primaryKey(),
  placeId: uuid('place_id')
    .notNull()
    .references(() => places.id, { onDelete: 'cascade' }),
  authorId: uuid('author_id')
    .notNull()
    .references(() => users.id),
  visitDate: date('visit_date'),
  answers: jsonb('answers').notNull(),
  body: text('body'),
  language: text('language'),
  moderationState: text('moderation_state').notNull().default('visible'),
  updatedAt: tstz('updated_at').notNull().defaultNow(),
  createdAt: createdAt(),
});
