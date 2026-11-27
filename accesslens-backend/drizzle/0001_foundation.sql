-- Hand-edited after drizzle-kit generate: drizzle-kit quotes custom column types,
-- which breaks "geography(Point, 4326)"; the quotes were removed. Re-apply this edit if regenerated.
CREATE TABLE "auth_sessions" (
	"id" uuid PRIMARY KEY NOT NULL,
	"user_id" uuid NOT NULL,
	"refresh_token_hash" "bytea" NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"rotated_from_id" uuid,
	"revoked_at" timestamp with time zone,
	"client_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "auth_sessions_refresh_token_hash_unique" UNIQUE("refresh_token_hash")
);
--> statement-breakpoint
CREATE TABLE "checkpoints" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL,
	"floor_id" uuid,
	"type" text NOT NULL,
	"name" text NOT NULL,
	"is_primary_entrance" boolean DEFAULT false NOT NULL,
	"on_main_route" boolean DEFAULT true NOT NULL,
	"location" geography(Point, 4326),
	"location_accuracy_m" real,
	"status" text DEFAULT 'active' NOT NULL,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"created_by" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "checkpoints_type_check" CHECK ("checkpoints"."type" IN ('entrance', 'lobby', 'corridor', 'elevator', 'stairs', 'ramp', 'restroom', 'room', 'seating_area', 'parking', 'outdoor_path', 'other')),
	CONSTRAINT "checkpoints_status_check" CHECK ("checkpoints"."status" IN ('active', 'archived')),
	CONSTRAINT "checkpoints_primary_is_entrance" CHECK ("checkpoints"."type" = 'entrance' OR NOT "checkpoints"."is_primary_entrance")
);
--> statement-breakpoint
CREATE TABLE "invite_codes" (
	"id" uuid PRIMARY KEY NOT NULL,
	"code_hash" "bytea" NOT NULL,
	"role_granted" text NOT NULL,
	"max_uses" integer NOT NULL,
	"uses" integer DEFAULT 0 NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"created_by" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "invite_codes_code_hash_unique" UNIQUE("code_hash"),
	CONSTRAINT "invite_codes_role_granted_check" CHECK ("invite_codes"."role_granted" IN ('contributor', 'verifier')),
	CONSTRAINT "invite_codes_max_uses_check" CHECK ("invite_codes"."max_uses" > 0),
	CONSTRAINT "invite_codes_uses_check" CHECK ("invite_codes"."uses" <= "invite_codes"."max_uses")
);
--> statement-breakpoint
CREATE TABLE "place_external_refs" (
	"place_id" uuid NOT NULL,
	"provider" text NOT NULL,
	"external_id" text NOT NULL,
	"attribution" text,
	"license" text,
	"retrieved_at" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "place_external_refs_place_id_provider_pk" PRIMARY KEY("place_id","provider"),
	CONSTRAINT "place_external_refs_provider_external_id_unique" UNIQUE("provider","external_id"),
	CONSTRAINT "place_external_refs_provider_check" CHECK ("place_external_refs"."provider" IN ('apple_maps', 'osm'))
);
--> statement-breakpoint
CREATE TABLE "place_floors" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL,
	"level_index" smallint NOT NULL,
	"label" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "place_floors_place_id_level_index_unique" UNIQUE("place_id","level_index")
);
--> statement-breakpoint
CREATE TABLE "places" (
	"id" uuid PRIMARY KEY NOT NULL,
	"name" text NOT NULL,
	"category" text NOT NULL,
	"location" geography(Point, 4326) NOT NULL,
	"location_accuracy_m" real,
	"location_source" text NOT NULL,
	"address_text" text,
	"status" text DEFAULT 'active' NOT NULL,
	"merged_into_id" uuid,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"created_by" uuid,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "places_name_check" CHECK (length("places"."name") BETWEEN 1 AND 200),
	CONSTRAINT "places_category_check" CHECK ("places"."category" IN ('education', 'government', 'health', 'culture', 'food_drink', 'retail', 'transport_hub', 'park', 'sports', 'religious', 'office', 'accommodation', 'other')),
	CONSTRAINT "places_location_accuracy_m_check" CHECK ("places"."location_accuracy_m" >= 0),
	CONSTRAINT "places_location_source_check" CHECK ("places"."location_source" IN ('gps_capture', 'map_pin', 'osm_import', 'manual')),
	CONSTRAINT "places_status_check" CHECK ("places"."status" IN ('active', 'merged', 'archived', 'hidden')),
	CONSTRAINT "places_merged_needs_target" CHECK ("places"."status" <> 'merged' OR "places"."merged_into_id" IS NOT NULL)
);
--> statement-breakpoint
CREATE TABLE "users" (
	"id" uuid PRIMARY KEY NOT NULL,
	"kind" text NOT NULL,
	"role" text DEFAULT 'viewer' NOT NULL,
	"display_handle" text,
	"email" "citext",
	"auth_provider" text,
	"last_seen_at" timestamp with time zone,
	"deleted_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "users_display_handle_unique" UNIQUE("display_handle"),
	CONSTRAINT "users_email_unique" UNIQUE("email"),
	CONSTRAINT "users_kind_check" CHECK ("users"."kind" IN ('guest', 'registered')),
	CONSTRAINT "users_role_check" CHECK ("users"."role" IN ('viewer', 'contributor', 'verifier', 'moderator', 'admin')),
	CONSTRAINT "users_auth_provider_check" CHECK ("users"."auth_provider" IN ('guest', 'invite', 'apple'))
);
--> statement-breakpoint
ALTER TABLE "auth_sessions" ADD CONSTRAINT "auth_sessions_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "auth_sessions" ADD CONSTRAINT "auth_sessions_rotated_from_id_auth_sessions_id_fk" FOREIGN KEY ("rotated_from_id") REFERENCES "public"."auth_sessions"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "checkpoints" ADD CONSTRAINT "checkpoints_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "checkpoints" ADD CONSTRAINT "checkpoints_floor_id_place_floors_id_fk" FOREIGN KEY ("floor_id") REFERENCES "public"."place_floors"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "checkpoints" ADD CONSTRAINT "checkpoints_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "invite_codes" ADD CONSTRAINT "invite_codes_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "place_external_refs" ADD CONSTRAINT "place_external_refs_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "place_floors" ADD CONSTRAINT "place_floors_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "places" ADD CONSTRAINT "places_merged_into_id_places_id_fk" FOREIGN KEY ("merged_into_id") REFERENCES "public"."places"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "places" ADD CONSTRAINT "places_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "auth_sessions_user" ON "auth_sessions" USING btree ("user_id");--> statement-breakpoint
CREATE INDEX "checkpoints_place" ON "checkpoints" USING btree ("place_id");--> statement-breakpoint
CREATE UNIQUE INDEX "one_primary_entrance" ON "checkpoints" USING btree ("place_id") WHERE "checkpoints"."is_primary_entrance";--> statement-breakpoint
CREATE INDEX "places_location_gix" ON "places" USING gist ("location");--> statement-breakpoint
CREATE INDEX "places_name_trgm" ON "places" USING gin ("name" gin_trgm_ops);--> statement-breakpoint
CREATE INDEX "places_active_category" ON "places" USING btree ("category") WHERE "places"."status" = 'active';