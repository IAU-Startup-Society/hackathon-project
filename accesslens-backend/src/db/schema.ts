/**
 * Phase 01 tables, normative DDL in docs/accesslens/06-data-model.md §4.1–4.3.
 * Columns marked † there (Phase 07: frame_id, local_xyz) are not created yet.
 * Spatial columns are read/written only through raw SQL in the spatial repository.
 */
import { sql } from 'drizzle-orm';
import {
  AnyPgColumn,
  boolean,
  check,
  index,
  integer,
  pgTable,
  primaryKey,
  real,
  smallint,
  text,
  timestamp,
  unique,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { bytea, citext, geographyPoint } from './columns.js';
import {
  AUTH_PROVIDERS,
  CHECKPOINT_STATUSES,
  CHECKPOINT_TYPES,
  EXTERNAL_PROVIDERS,
  INVITE_ROLES,
  LOCATION_SOURCES,
  PLACE_CATEGORIES,
  PLACE_STATUSES,
  USER_KINDS,
  USER_ROLES,
  inList,
} from './enums.js';

const tstz = (name: string) => timestamp(name, { withTimezone: true, mode: 'date' });
const createdAt = () => tstz('created_at').notNull().defaultNow();

// ---------------------------------------------------------------- 4.1 Identity and access

export const users = pgTable(
  'users',
  {
    id: uuid('id').primaryKey(),
    kind: text('kind').notNull(),
    role: text('role').notNull().default('viewer'),
    displayHandle: text('display_handle').unique(),
    email: citext('email').unique(),
    authProvider: text('auth_provider'),
    lastSeenAt: tstz('last_seen_at'),
    deletedAt: tstz('deleted_at'),
    createdAt: createdAt(),
  },
  (t) => [
    check('users_kind_check', sql`${t.kind} IN (${sql.raw(inList(USER_KINDS))})`),
    check('users_role_check', sql`${t.role} IN (${sql.raw(inList(USER_ROLES))})`),
    check('users_auth_provider_check', sql`${t.authProvider} IN (${sql.raw(inList(AUTH_PROVIDERS))})`),
  ],
);

export const authSessions = pgTable(
  'auth_sessions',
  {
    id: uuid('id').primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    refreshTokenHash: bytea('refresh_token_hash').notNull().unique(),
    expiresAt: tstz('expires_at').notNull(),
    rotatedFromId: uuid('rotated_from_id').references((): AnyPgColumn => authSessions.id),
    revokedAt: tstz('revoked_at'),
    clientLabel: text('client_label'),
    createdAt: createdAt(),
  },
  // Not in 06 §4.1: lookups by user, and a session can be rotated at most once. The unique
  // index makes two concurrent refreshes with the same token collide, which is then treated
  // as refresh-token reuse (07 §3.1). A rotated session keeps revoked_at NULL; "has a child" = rotated.
  (t) => [
    index('auth_sessions_user').on(t.userId),
    uniqueIndex('auth_sessions_rotated_from_unique').on(t.rotatedFromId),
  ],
);

export const inviteCodes = pgTable(
  'invite_codes',
  {
    id: uuid('id').primaryKey(),
    codeHash: bytea('code_hash').notNull().unique(),
    roleGranted: text('role_granted').notNull(),
    maxUses: integer('max_uses').notNull(),
    uses: integer('uses').notNull().default(0),
    expiresAt: tstz('expires_at').notNull(),
    createdBy: uuid('created_by').references(() => users.id),
    createdAt: createdAt(),
  },
  (t) => [
    check('invite_codes_role_granted_check', sql`${t.roleGranted} IN (${sql.raw(inList(INVITE_ROLES))})`),
    check('invite_codes_max_uses_check', sql`${t.maxUses} > 0`),
    check('invite_codes_uses_check', sql`${t.uses} <= ${t.maxUses}`),
  ],
);

// ---------------------------------------------------------------- 4.2 Places

export const places = pgTable(
  'places',
  {
    id: uuid('id').primaryKey(),
    name: text('name').notNull(),
    category: text('category').notNull(),
    location: geographyPoint('location').notNull(),
    locationAccuracyM: real('location_accuracy_m'),
    locationSource: text('location_source').notNull(),
    addressText: text('address_text'),
    status: text('status').notNull().default('active'),
    mergedIntoId: uuid('merged_into_id').references((): AnyPgColumn => places.id),
    isFixture: boolean('is_fixture').notNull().default(false),
    createdBy: uuid('created_by').references(() => users.id),
    updatedAt: tstz('updated_at').notNull().defaultNow(),
    createdAt: createdAt(),
  },
  (t) => [
    check('places_name_check', sql`length(${t.name}) BETWEEN 1 AND 200`),
    // 06 lists the category registry in a comment only; enforced here so the DB matches the contract.
    check('places_category_check', sql`${t.category} IN (${sql.raw(inList(PLACE_CATEGORIES))})`),
    check('places_location_accuracy_m_check', sql`${t.locationAccuracyM} >= 0`),
    check('places_location_source_check', sql`${t.locationSource} IN (${sql.raw(inList(LOCATION_SOURCES))})`),
    check('places_status_check', sql`${t.status} IN (${sql.raw(inList(PLACE_STATUSES))})`),
    check('places_merged_needs_target', sql`${t.status} <> 'merged' OR ${t.mergedIntoId} IS NOT NULL`),
    index('places_location_gix').using('gist', t.location),
    // Planar index for map-viewport (bbox) queries. A lat/lon envelope cast to geography gets
    // great-circle edges: boxes ≥ 180° wide fail ("antipodal edge") and wide boxes match the
    // wrong area. The viewport filter therefore runs on location::geometry (see places.repository.ts).
    index('places_location_geom_gix').using('gist', sql`(${t.location}::geometry)`),
    index('places_name_trgm').using('gin', t.name.op('gin_trgm_ops')),
    index('places_active_category').on(t.category).where(sql`${t.status} = 'active'`),
  ],
);

export const placeExternalRefs = pgTable(
  'place_external_refs',
  {
    placeId: uuid('place_id')
      .notNull()
      .references(() => places.id, { onDelete: 'cascade' }),
    provider: text('provider').notNull(),
    externalId: text('external_id').notNull(),
    attribution: text('attribution'),
    license: text('license'),
    retrievedAt: tstz('retrieved_at').notNull(),
    createdAt: createdAt(),
  },
  (t) => [
    primaryKey({ columns: [t.placeId, t.provider] }),
    unique('place_external_refs_provider_external_id_unique').on(t.provider, t.externalId),
    check('place_external_refs_provider_check', sql`${t.provider} IN (${sql.raw(inList(EXTERNAL_PROVIDERS))})`),
  ],
);

export const placeFloors = pgTable(
  'place_floors',
  {
    id: uuid('id').primaryKey(),
    placeId: uuid('place_id')
      .notNull()
      .references(() => places.id, { onDelete: 'cascade' }),
    levelIndex: smallint('level_index').notNull(),
    label: text('label').notNull(),
    createdAt: createdAt(),
  },
  (t) => [unique('place_floors_place_id_level_index_unique').on(t.placeId, t.levelIndex)],
);

// ---------------------------------------------------------------- 4.3 Checkpoints

export const checkpoints = pgTable(
  'checkpoints',
  {
    id: uuid('id').primaryKey(),
    placeId: uuid('place_id')
      .notNull()
      .references(() => places.id, { onDelete: 'cascade' }),
    floorId: uuid('floor_id').references(() => placeFloors.id),
    type: text('type').notNull(),
    name: text('name').notNull(),
    isPrimaryEntrance: boolean('is_primary_entrance').notNull().default(false),
    onMainRoute: boolean('on_main_route').notNull().default(true),
    location: geographyPoint('location'),
    locationAccuracyM: real('location_accuracy_m'),
    status: text('status').notNull().default('active'),
    isFixture: boolean('is_fixture').notNull().default(false),
    createdBy: uuid('created_by').references(() => users.id),
    createdAt: createdAt(),
  },
  (t) => [
    check('checkpoints_type_check', sql`${t.type} IN (${sql.raw(inList(CHECKPOINT_TYPES))})`),
    check('checkpoints_status_check', sql`${t.status} IN (${sql.raw(inList(CHECKPOINT_STATUSES))})`),
    check('checkpoints_primary_is_entrance', sql`${t.type} = 'entrance' OR NOT ${t.isPrimaryEntrance}`),
    index('checkpoints_place').on(t.placeId),
    uniqueIndex('one_primary_entrance').on(t.placeId).where(sql`${t.isPrimaryEntrance}`),
  ],
);
