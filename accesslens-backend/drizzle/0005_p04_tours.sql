-- Phase 04 (AccessView + AccessCapture): checkpoint_connections, tours, tour_nodes, tour_links, hotspots.
-- Hand-written custom migration (PARALLEL-WORK §4). Normative DDL: docs/accesslens/06-data-model.md §4.3, §4.8.
-- Enum lists equal the registries in @accesslens/contracts (registry.ts CONNECTION_MODES, tours.ts);
-- test/integration/tours-schema.test.ts compares them with the CHECK constraints.
-- jsonb CHECKs are wrapped in coalesce(…, false): a missing key yields NULL, and a CHECK only rejects FALSE.
-- Deviations from 06 (recorded in 06 §4.8):
--   * Author text is bilingual (ADR-017; 09 §6.3 step 6): tours.title, tour_nodes.caption, tour_links.label and
--     hotspots.label_override are jsonb {"en": "...", "tr": "..."} with both languages non-empty, not text.
--   * created_at on every table; created_by on tour_links/tour_nodes is not added (the tour's author owns them).
--   * Extra integrity: anchor jsonb shape CHECKs, one link per (from, to), unique sort_index per tour, at most one
--     published tour per (place, kind), published tours need published_at, info hotspots need a label.
--   * Adds the FK observations.connection_id → checkpoint_connections that Phase 02 left out (PARALLEL-WORK §10).
CREATE TABLE "checkpoint_connections" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL,
	"from_checkpoint_id" uuid NOT NULL,
	"to_checkpoint_id" uuid NOT NULL,
	"mode" text NOT NULL,
	"is_bidirectional" boolean DEFAULT true NOT NULL,
	"note" text,
	"created_by" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "checkpoint_connections_mode_check" CHECK ("checkpoint_connections"."mode" IN ('walkway', 'door', 'ramp', 'stairs', 'elevator', 'platform_lift', 'escalator', 'unknown')),
	CONSTRAINT "checkpoint_connections_distinct_ends" CHECK ("checkpoint_connections"."from_checkpoint_id" <> "checkpoint_connections"."to_checkpoint_id"),
	CONSTRAINT "checkpoint_connections_note_check" CHECK ("checkpoint_connections"."note" IS NULL OR length("checkpoint_connections"."note") BETWEEN 1 AND 500),
	CONSTRAINT "checkpoint_connections_from_to_mode_unique" UNIQUE("from_checkpoint_id", "to_checkpoint_id", "mode")
);
--> statement-breakpoint
CREATE TABLE "tours" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL,
	"kind" text NOT NULL,
	"title" jsonb NOT NULL,
	"status" text DEFAULT 'draft' NOT NULL,
	"version" integer DEFAULT 1 NOT NULL,
	"start_node_id" uuid,
	"capture_permission" text NOT NULL,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"created_by" uuid,
	"published_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "tours_kind_check" CHECK ("tours"."kind" IN ('photo_walkthrough', 'panorama_360', 'mesh_3d')),
	CONSTRAINT "tours_status_check" CHECK ("tours"."status" IN ('draft', 'published', 'archived')),
	CONSTRAINT "tours_version_check" CHECK ("tours"."version" >= 1),
	CONSTRAINT "tours_title_check" CHECK (coalesce(jsonb_typeof("tours"."title") = 'object' AND jsonb_typeof("tours"."title"->'en') = 'string' AND jsonb_typeof("tours"."title"->'tr') = 'string' AND length(btrim("tours"."title"->>'en')) > 0 AND length(btrim("tours"."title"->>'tr')) > 0, false)),
	CONSTRAINT "tours_capture_permission_check" CHECK (length(btrim("tours"."capture_permission")) BETWEEN 3 AND 300),
	CONSTRAINT "tours_published_needs_date" CHECK ("tours"."status" <> 'published' OR "tours"."published_at" IS NOT NULL),
	CONSTRAINT "tours_place_id_kind_version_unique" UNIQUE("place_id", "kind", "version")
);
--> statement-breakpoint
CREATE TABLE "tour_nodes" (
	"id" uuid PRIMARY KEY NOT NULL,
	"tour_id" uuid NOT NULL,
	"checkpoint_id" uuid,
	"media_asset_id" uuid NOT NULL,
	"projection" text NOT NULL,
	"initial_yaw_deg" real DEFAULT 0 NOT NULL,
	"initial_pitch_deg" real DEFAULT 0 NOT NULL,
	"horizontal_fov_deg" real,
	"north_offset_deg" real,
	"floor_id" uuid,
	"caption" jsonb NOT NULL,
	"sort_index" integer NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "tour_nodes_projection_check" CHECK ("tour_nodes"."projection" IN ('flat', 'equirectangular', 'cylindrical_partial')),
	CONSTRAINT "tour_nodes_initial_yaw_deg_check" CHECK ("tour_nodes"."initial_yaw_deg" >= -180 AND "tour_nodes"."initial_yaw_deg" <= 180),
	CONSTRAINT "tour_nodes_initial_pitch_deg_check" CHECK ("tour_nodes"."initial_pitch_deg" >= -90 AND "tour_nodes"."initial_pitch_deg" <= 90),
	CONSTRAINT "tour_nodes_horizontal_fov_deg_check" CHECK ("tour_nodes"."horizontal_fov_deg" IS NULL OR ("tour_nodes"."horizontal_fov_deg" >= 1 AND "tour_nodes"."horizontal_fov_deg" <= 360)),
	CONSTRAINT "tour_nodes_caption_check" CHECK (coalesce(jsonb_typeof("tour_nodes"."caption") = 'object' AND jsonb_typeof("tour_nodes"."caption"->'en') = 'string' AND jsonb_typeof("tour_nodes"."caption"->'tr') = 'string' AND length(btrim("tour_nodes"."caption"->>'en')) > 0 AND length(btrim("tour_nodes"."caption"->>'tr')) > 0, false)),
	CONSTRAINT "tour_nodes_tour_id_sort_index_unique" UNIQUE("tour_id", "sort_index")
);
--> statement-breakpoint
CREATE TABLE "tour_links" (
	"id" uuid PRIMARY KEY NOT NULL,
	"tour_id" uuid NOT NULL,
	"from_node_id" uuid NOT NULL,
	"to_node_id" uuid NOT NULL,
	"anchor" jsonb NOT NULL,
	"label" jsonb NOT NULL,
	"checkpoint_connection_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "tour_links_distinct_ends" CHECK ("tour_links"."from_node_id" <> "tour_links"."to_node_id"),
	CONSTRAINT "tour_links_anchor_check" CHECK (coalesce(
		("tour_links"."anchor"->>'kind' = 'image'
			AND jsonb_typeof("tour_links"."anchor"->'x') = 'number' AND jsonb_typeof("tour_links"."anchor"->'y') = 'number'
			AND ("tour_links"."anchor"->>'x')::float8 BETWEEN 0 AND 1 AND ("tour_links"."anchor"->>'y')::float8 BETWEEN 0 AND 1)
		OR ("tour_links"."anchor"->>'kind' = 'spherical'
			AND jsonb_typeof("tour_links"."anchor"->'yawDeg') = 'number' AND jsonb_typeof("tour_links"."anchor"->'pitchDeg') = 'number'
			AND ("tour_links"."anchor"->>'yawDeg')::float8 BETWEEN -180 AND 180 AND ("tour_links"."anchor"->>'pitchDeg')::float8 BETWEEN -90 AND 90), false)),
	CONSTRAINT "tour_links_label_check" CHECK (coalesce(jsonb_typeof("tour_links"."label") = 'object' AND jsonb_typeof("tour_links"."label"->'en') = 'string' AND jsonb_typeof("tour_links"."label"->'tr') = 'string' AND length(btrim("tour_links"."label"->>'en')) > 0 AND length(btrim("tour_links"."label"->>'tr')) > 0, false)),
	CONSTRAINT "tour_links_from_to_unique" UNIQUE("from_node_id", "to_node_id")
);
--> statement-breakpoint
CREATE TABLE "hotspots" (
	"id" uuid PRIMARY KEY NOT NULL,
	"node_id" uuid NOT NULL,
	"kind" text NOT NULL,
	"observation_id" uuid,
	"anchor" jsonb NOT NULL,
	"label_override" jsonb,
	"created_by" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "hotspots_kind_check" CHECK ("hotspots"."kind" IN ('observation', 'info')),
	CONSTRAINT "hotspots_observation_needs_id" CHECK ("hotspots"."kind" <> 'observation' OR "hotspots"."observation_id" IS NOT NULL),
	CONSTRAINT "hotspots_info_needs_label" CHECK ("hotspots"."kind" <> 'info' OR ("hotspots"."label_override" IS NOT NULL AND "hotspots"."observation_id" IS NULL)),
	CONSTRAINT "hotspots_anchor_check" CHECK (coalesce(
		("hotspots"."anchor"->>'kind' = 'image'
			AND jsonb_typeof("hotspots"."anchor"->'x') = 'number' AND jsonb_typeof("hotspots"."anchor"->'y') = 'number'
			AND ("hotspots"."anchor"->>'x')::float8 BETWEEN 0 AND 1 AND ("hotspots"."anchor"->>'y')::float8 BETWEEN 0 AND 1)
		OR ("hotspots"."anchor"->>'kind' = 'spherical'
			AND jsonb_typeof("hotspots"."anchor"->'yawDeg') = 'number' AND jsonb_typeof("hotspots"."anchor"->'pitchDeg') = 'number'
			AND ("hotspots"."anchor"->>'yawDeg')::float8 BETWEEN -180 AND 180 AND ("hotspots"."anchor"->>'pitchDeg')::float8 BETWEEN -90 AND 90), false)),
	CONSTRAINT "hotspots_label_override_check" CHECK ("hotspots"."label_override" IS NULL OR coalesce(jsonb_typeof("hotspots"."label_override") = 'object' AND jsonb_typeof("hotspots"."label_override"->'en') = 'string' AND jsonb_typeof("hotspots"."label_override"->'tr') = 'string' AND length(btrim("hotspots"."label_override"->>'en')) > 0 AND length(btrim("hotspots"."label_override"->>'tr')) > 0, false))
);
--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_from_checkpoint_id_checkpoints_id_fk" FOREIGN KEY ("from_checkpoint_id") REFERENCES "public"."checkpoints"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_to_checkpoint_id_checkpoints_id_fk" FOREIGN KEY ("to_checkpoint_id") REFERENCES "public"."checkpoints"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tours" ADD CONSTRAINT "tours_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tours" ADD CONSTRAINT "tours_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_nodes" ADD CONSTRAINT "tour_nodes_tour_id_tours_id_fk" FOREIGN KEY ("tour_id") REFERENCES "public"."tours"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_nodes" ADD CONSTRAINT "tour_nodes_checkpoint_id_checkpoints_id_fk" FOREIGN KEY ("checkpoint_id") REFERENCES "public"."checkpoints"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_nodes" ADD CONSTRAINT "tour_nodes_media_asset_id_media_assets_id_fk" FOREIGN KEY ("media_asset_id") REFERENCES "public"."media_assets"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_nodes" ADD CONSTRAINT "tour_nodes_floor_id_place_floors_id_fk" FOREIGN KEY ("floor_id") REFERENCES "public"."place_floors"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tours" ADD CONSTRAINT "tours_start_node_id_tour_nodes_id_fk" FOREIGN KEY ("start_node_id") REFERENCES "public"."tour_nodes"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_links" ADD CONSTRAINT "tour_links_tour_id_tours_id_fk" FOREIGN KEY ("tour_id") REFERENCES "public"."tours"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_links" ADD CONSTRAINT "tour_links_from_node_id_tour_nodes_id_fk" FOREIGN KEY ("from_node_id") REFERENCES "public"."tour_nodes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_links" ADD CONSTRAINT "tour_links_to_node_id_tour_nodes_id_fk" FOREIGN KEY ("to_node_id") REFERENCES "public"."tour_nodes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tour_links" ADD CONSTRAINT "tour_links_checkpoint_connection_id_checkpoint_connections_id_fk" FOREIGN KEY ("checkpoint_connection_id") REFERENCES "public"."checkpoint_connections"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "hotspots" ADD CONSTRAINT "hotspots_node_id_tour_nodes_id_fk" FOREIGN KEY ("node_id") REFERENCES "public"."tour_nodes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "hotspots" ADD CONSTRAINT "hotspots_observation_id_observations_id_fk" FOREIGN KEY ("observation_id") REFERENCES "public"."observations"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "hotspots" ADD CONSTRAINT "hotspots_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_connection_id_checkpoint_connections_id_fk" FOREIGN KEY ("connection_id") REFERENCES "public"."checkpoint_connections"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "checkpoint_connections_place" ON "checkpoint_connections" USING btree ("place_id");--> statement-breakpoint
CREATE INDEX "checkpoint_connections_to" ON "checkpoint_connections" USING btree ("to_checkpoint_id");--> statement-breakpoint
CREATE INDEX "tours_place_published" ON "tours" USING btree ("place_id") WHERE "tours"."status" = 'published';--> statement-breakpoint
CREATE UNIQUE INDEX "tours_one_published_per_kind" ON "tours" USING btree ("place_id", "kind") WHERE "tours"."status" = 'published';--> statement-breakpoint
CREATE INDEX "tour_nodes_media_asset" ON "tour_nodes" USING btree ("media_asset_id");--> statement-breakpoint
CREATE INDEX "tour_links_tour" ON "tour_links" USING btree ("tour_id");--> statement-breakpoint
CREATE INDEX "tour_links_to_node" ON "tour_links" USING btree ("to_node_id");--> statement-breakpoint
CREATE INDEX "hotspots_node" ON "hotspots" USING btree ("node_id");--> statement-breakpoint
CREATE INDEX "hotspots_observation" ON "hotspots" USING btree ("observation_id") WHERE "hotspots"."observation_id" IS NOT NULL;
