-- Phase 02 (Lens + AI): scans, media_assets, scan_frames, ai_analyses, observations, spatial_anchors.
-- Hand-written custom migration (PARALLEL-WORK §4). Normative DDL: docs/accesslens/06-data-model.md §4.4–4.6,
-- trust constraints §5. Enum lists equal the registries in @accesslens/contracts (registry.ts, media.ts,
-- observations.ts); test/integration/lens-schema.test.ts compares them with the CHECK constraints.
-- Deviations from 06, all additive:
--   * observations.connection_id has NO foreign key yet: checkpoint_connections is a Phase 04 table.
--     Phase 04 adds "observations_connection_id_checkpoint_connections_id_fk" in its own migration.
--   * Extra indexes for owner lookups and the purge job; scan_frames ↔ ai_analyses index.
--   * scans.retention_until is set by the API (now() + 7 days, 06 §8), no column default.
CREATE TABLE "scans" (
	"id" uuid PRIMARY KEY NOT NULL,
	"owner_id" uuid NOT NULL,
	"place_id" uuid,
	"checkpoint_id" uuid,
	"device_tier" text NOT NULL,
	"app_version" text NOT NULL,
	"ar_session_id" uuid,
	"status" text DEFAULT 'open' NOT NULL,
	"retention_until" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "scans_device_tier_check" CHECK ("scans"."device_tier" IN ('lidar', 'ar', 'photo_only')),
	CONSTRAINT "scans_status_check" CHECK ("scans"."status" IN ('open', 'submitted', 'published', 'abandoned')),
	CONSTRAINT "scans_app_version_check" CHECK (length("scans"."app_version") BETWEEN 1 AND 32)
);
--> statement-breakpoint
CREATE TABLE "media_assets" (
	"id" uuid PRIMARY KEY NOT NULL,
	"owner_id" uuid NOT NULL,
	"kind" text NOT NULL,
	"storage_key" text NOT NULL,
	"mime_type" text NOT NULL,
	"byte_size" bigint NOT NULL,
	"width" integer,
	"height" integer,
	"sha256" bytea,
	"status" text DEFAULT 'pending_upload' NOT NULL,
	"visibility" text DEFAULT 'private' NOT NULL,
	"metadata_stripped" boolean DEFAULT false NOT NULL,
	"redaction_status" text DEFAULT 'pending' NOT NULL,
	"captured_at" timestamp with time zone,
	"place_id" uuid,
	"retention_until" timestamp with time zone,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"deleted_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "media_assets_storage_key_unique" UNIQUE("storage_key"),
	CONSTRAINT "media_assets_kind_check" CHECK ("media_assets"."kind" IN ('keyframe', 'photo', 'panorama_equirect', 'panorama_partial', 'thumbnail', 'report_pdf', 'ar_world_map', 'mesh_usdz')),
	CONSTRAINT "media_assets_mime_type_check" CHECK ("media_assets"."mime_type" IN ('image/jpeg', 'image/heic', 'image/png', 'application/pdf', 'application/octet-stream', 'model/vnd.usdz+zip')),
	CONSTRAINT "media_assets_byte_size_check" CHECK ("media_assets"."byte_size" > 0),
	CONSTRAINT "media_assets_status_check" CHECK ("media_assets"."status" IN ('pending_upload', 'uploaded', 'processing', 'ready', 'rejected', 'deleted')),
	CONSTRAINT "media_assets_visibility_check" CHECK ("media_assets"."visibility" IN ('private', 'public')),
	CONSTRAINT "media_assets_redaction_status_check" CHECK ("media_assets"."redaction_status" IN ('pending', 'auto_applied', 'none_detected', 'reviewed', 'failed')),
	-- 06 §5: public media must be processed, metadata-stripped and redaction-checked.
	CONSTRAINT "public_media_is_clean" CHECK ("media_assets"."visibility" <> 'public' OR ("media_assets"."status" = 'ready' AND "media_assets"."metadata_stripped" AND "media_assets"."redaction_status" IN ('auto_applied', 'none_detected', 'reviewed')))
);
--> statement-breakpoint
CREATE TABLE "scan_frames" (
	"id" uuid PRIMARY KEY NOT NULL,
	"scan_id" uuid NOT NULL,
	"media_asset_id" uuid NOT NULL,
	"client_frame_id" uuid NOT NULL,
	"captured_at" timestamp with time zone NOT NULL,
	"image_width" integer NOT NULL,
	"image_height" integer NOT NULL,
	"orientation" text NOT NULL,
	"camera_intrinsics" real[],
	"sensor_width" integer,
	"sensor_height" integer,
	"camera_transform" real[],
	"tracking_state" text,
	"has_scene_depth" boolean DEFAULT false NOT NULL,
	"device_location" geography(Point, 4326),
	"device_location_accuracy_m" real,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "scan_frames_scan_id_client_frame_id_unique" UNIQUE("scan_id","client_frame_id"),
	CONSTRAINT "scan_frames_orientation_check" CHECK ("scan_frames"."orientation" IN ('up', 'right', 'down', 'left')),
	CONSTRAINT "scan_frames_tracking_state_check" CHECK ("scan_frames"."tracking_state" IN ('normal', 'limited_initializing', 'limited_excessive_motion', 'limited_insufficient_features', 'limited_relocalizing', 'not_available')),
	CONSTRAINT "scan_frames_camera_intrinsics_check" CHECK ("scan_frames"."camera_intrinsics" IS NULL OR cardinality("scan_frames"."camera_intrinsics") = 9),
	CONSTRAINT "scan_frames_camera_transform_check" CHECK ("scan_frames"."camera_transform" IS NULL OR cardinality("scan_frames"."camera_transform") = 16),
	CONSTRAINT "scan_frames_image_size_check" CHECK ("scan_frames"."image_width" > 0 AND "scan_frames"."image_height" > 0)
);
--> statement-breakpoint
CREATE TABLE "ai_analyses" (
	"id" uuid PRIMARY KEY NOT NULL,
	"scan_frame_id" uuid NOT NULL,
	"provider" text NOT NULL,
	"model" text NOT NULL,
	"prompt_version" text NOT NULL,
	"schema_version" text NOT NULL,
	"status" text NOT NULL,
	"scene_type" text,
	"scene_quality" text,
	"latency_ms" integer,
	"input_tokens" integer,
	"output_tokens" integer,
	"cost_estimate_micro_usd" bigint,
	"raw_output_key" text,
	"error_code" text,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "ai_analyses_provider_check" CHECK ("ai_analyses"."provider" IN ('gemini', 'openai', 'anthropic', 'fixture')),
	CONSTRAINT "ai_analyses_status_check" CHECK ("ai_analyses"."status" IN ('succeeded', 'invalid_output', 'provider_error', 'timeout', 'rejected_input', 'budget_exceeded')),
	CONSTRAINT "ai_analyses_scene_type_check" CHECK ("ai_analyses"."scene_type" IN ('building_entrance', 'corridor', 'room', 'restroom', 'elevator_area', 'stairwell', 'outdoor_path', 'street_crossing', 'parking', 'other', 'not_relevant')),
	CONSTRAINT "ai_analyses_scene_quality_check" CHECK ("ai_analyses"."scene_quality" IN ('good', 'dark', 'blurry', 'obstructed', 'not_relevant')),
	CONSTRAINT "ai_analyses_fixture_provider_check" CHECK (NOT "ai_analyses"."is_fixture" OR "ai_analyses"."provider" = 'fixture')
);
--> statement-breakpoint
CREATE TABLE "observations" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid,
	"checkpoint_id" uuid,
	"connection_id" uuid,
	"scan_id" uuid,
	"scan_frame_id" uuid,
	"ai_analysis_id" uuid,
	"feature_type" text NOT NULL,
	"attributes" jsonb DEFAULT '{}'::jsonb NOT NULL,
	"attributes_schema_version" text NOT NULL,
	"origin" text NOT NULL,
	"review_state" text NOT NULL,
	"visibility" text DEFAULT 'private' NOT NULL,
	"verification_level" text DEFAULT 'none' NOT NULL,
	"region_hint" jsonb,
	"temporal_class" text NOT NULL,
	"observed_at" timestamp with time zone NOT NULL,
	"valid_until" timestamp with time zone,
	"superseded_by" uuid,
	"created_by" uuid NOT NULL,
	"confirmed_by" uuid,
	"confirmed_at" timestamp with time zone,
	"published_at" timestamp with time zone,
	"hidden_reason" text,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "observations_feature_type_check" CHECK ("observations"."feature_type" IN ('entrance', 'stairs', 'step', 'threshold', 'ramp', 'curb_ramp', 'raised_curb', 'door', 'handrail', 'elevator', 'platform_lift', 'escalator', 'passage', 'passage_narrowing', 'surface', 'obstruction', 'seating', 'accessible_restroom', 'accessible_parking', 'route_check', 'place_survey')),
	CONSTRAINT "observations_origin_check" CHECK ("observations"."origin" IN ('ai_suggested', 'manual', 'venue_declared', 'imported')),
	CONSTRAINT "observations_review_state_check" CHECK ("observations"."review_state" IN ('suggested', 'confirmed', 'corrected', 'rejected')),
	CONSTRAINT "observations_visibility_check" CHECK ("observations"."visibility" IN ('private', 'published', 'hidden')),
	CONSTRAINT "observations_verification_level_check" CHECK ("observations"."verification_level" IN ('none', 'contributor_confirmed', 'community_corroborated', 'professionally_verified')),
	CONSTRAINT "observations_temporal_class_check" CHECK ("observations"."temporal_class" IN ('structural', 'operational', 'temporary', 'route_check')),
	CONSTRAINT "observations_attributes_is_object" CHECK (jsonb_typeof("observations"."attributes") = 'object'),
	-- 06 §5 trust constraints.
	CONSTRAINT "ai_suggestions_stay_private" CHECK (NOT ("observations"."review_state" = 'suggested' AND "observations"."visibility" <> 'private')),
	CONSTRAINT "rejected_not_published" CHECK (NOT ("observations"."review_state" = 'rejected' AND "observations"."visibility" = 'published')),
	CONSTRAINT "published_needs_place_and_confirmer" CHECK ("observations"."visibility" <> 'published' OR ("observations"."place_id" IS NOT NULL AND "observations"."confirmed_by" IS NOT NULL AND "observations"."published_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "spatial_anchors" (
	"id" uuid PRIMARY KEY NOT NULL,
	"observation_id" uuid NOT NULL,
	"frame_kind" text NOT NULL,
	"frame_ref" text NOT NULL,
	"transform" real[],
	"local_xyz" real[],
	"position" geography(Point, 4326),
	"placement_method" text NOT NULL,
	"tracking_state" text,
	"uncertainty_m" real,
	"device_model" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "spatial_anchors_frame_kind_check" CHECK ("spatial_anchors"."frame_kind" IN ('ar_session', 'ar_world_map', 'venue_local', 'wgs84')),
	CONSTRAINT "spatial_anchors_placement_method_check" CHECK ("spatial_anchors"."placement_method" IN ('auto_depth', 'auto_raycast', 'user_tap', 'map_pin')),
	CONSTRAINT "spatial_anchors_transform_check" CHECK ("spatial_anchors"."transform" IS NULL OR cardinality("spatial_anchors"."transform") = 16),
	CONSTRAINT "spatial_anchors_local_xyz_check" CHECK ("spatial_anchors"."local_xyz" IS NULL OR cardinality("spatial_anchors"."local_xyz") = 3),
	CONSTRAINT "spatial_anchors_uncertainty_m_check" CHECK ("spatial_anchors"."uncertainty_m" IS NULL OR "spatial_anchors"."uncertainty_m" >= 0)
);
--> statement-breakpoint
ALTER TABLE "scans" ADD CONSTRAINT "scans_owner_id_users_id_fk" FOREIGN KEY ("owner_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "scans" ADD CONSTRAINT "scans_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "scans" ADD CONSTRAINT "scans_checkpoint_id_checkpoints_id_fk" FOREIGN KEY ("checkpoint_id") REFERENCES "public"."checkpoints"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "media_assets" ADD CONSTRAINT "media_assets_owner_id_users_id_fk" FOREIGN KEY ("owner_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "media_assets" ADD CONSTRAINT "media_assets_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "scan_frames" ADD CONSTRAINT "scan_frames_scan_id_scans_id_fk" FOREIGN KEY ("scan_id") REFERENCES "public"."scans"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "scan_frames" ADD CONSTRAINT "scan_frames_media_asset_id_media_assets_id_fk" FOREIGN KEY ("media_asset_id") REFERENCES "public"."media_assets"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "ai_analyses" ADD CONSTRAINT "ai_analyses_scan_frame_id_scan_frames_id_fk" FOREIGN KEY ("scan_frame_id") REFERENCES "public"."scan_frames"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_checkpoint_id_checkpoints_id_fk" FOREIGN KEY ("checkpoint_id") REFERENCES "public"."checkpoints"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_scan_id_scans_id_fk" FOREIGN KEY ("scan_id") REFERENCES "public"."scans"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_scan_frame_id_scan_frames_id_fk" FOREIGN KEY ("scan_frame_id") REFERENCES "public"."scan_frames"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_ai_analysis_id_ai_analyses_id_fk" FOREIGN KEY ("ai_analysis_id") REFERENCES "public"."ai_analyses"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_superseded_by_observations_id_fk" FOREIGN KEY ("superseded_by") REFERENCES "public"."observations"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_confirmed_by_users_id_fk" FOREIGN KEY ("confirmed_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "spatial_anchors" ADD CONSTRAINT "spatial_anchors_observation_id_observations_id_fk" FOREIGN KEY ("observation_id") REFERENCES "public"."observations"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "scans_owner" ON "scans" USING btree ("owner_id");--> statement-breakpoint
CREATE INDEX "scans_retention" ON "scans" USING btree ("retention_until") WHERE "scans"."status" <> 'published';--> statement-breakpoint
CREATE INDEX "media_assets_owner" ON "media_assets" USING btree ("owner_id");--> statement-breakpoint
CREATE INDEX "media_assets_place_public" ON "media_assets" USING btree ("place_id") WHERE "media_assets"."visibility" = 'public';--> statement-breakpoint
CREATE INDEX "scan_frames_media_asset" ON "scan_frames" USING btree ("media_asset_id");--> statement-breakpoint
CREATE INDEX "ai_analyses_scan_frame" ON "ai_analyses" USING btree ("scan_frame_id");--> statement-breakpoint
CREATE INDEX "obs_place_published" ON "observations" USING btree ("place_id","feature_type") WHERE "observations"."visibility" = 'published';--> statement-breakpoint
CREATE INDEX "obs_checkpoint" ON "observations" USING btree ("checkpoint_id");--> statement-breakpoint
CREATE INDEX "obs_scan" ON "observations" USING btree ("scan_id");--> statement-breakpoint
CREATE INDEX "obs_connection" ON "observations" USING btree ("connection_id") WHERE "observations"."connection_id" IS NOT NULL;--> statement-breakpoint
CREATE INDEX "obs_ai_analysis" ON "observations" USING btree ("ai_analysis_id");--> statement-breakpoint
CREATE INDEX "spatial_anchors_observation" ON "spatial_anchors" USING btree ("observation_id");
