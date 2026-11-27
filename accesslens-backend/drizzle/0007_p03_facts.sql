-- Phase 03 (Map + AccessDNA): measurements, verifications, reviews (06 §4.6–4.7).
-- Hand-written (PARALLEL-WORK §4). Enum lists equal @accesslens/contracts facts.ts;
-- test/integration/facts-schema.test.ts compares them with these CHECK constraints.
-- Additions to 06 (recorded in phase-03): created_at on all three; measurements_unit_matches_quantity;
-- measurements_value_non_negative; reviews.answers must be a JSON object; lookup indexes.

CREATE TABLE "measurements" (
	"id" uuid PRIMARY KEY NOT NULL,
	"observation_id" uuid NOT NULL,
	"quantity" text NOT NULL,
	"value" numeric NOT NULL,
	"unit" text NOT NULL,
	"method" text NOT NULL,
	"uncertainty" numeric,
	"measured_at" timestamp with time zone NOT NULL,
	"measured_by" uuid,
	"device_model" text,
	"note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "measurements_quantity_check" CHECK ("measurements"."quantity" IN ('clear_width', 'slope', 'step_height', 'step_count', 'threshold_height', 'turning_diameter', 'ramp_length')),
	CONSTRAINT "measurements_unit_check" CHECK ("measurements"."unit" IN ('cm', 'mm', 'percent', 'degrees', 'count')),
	CONSTRAINT "measurements_method_check" CHECK ("measurements"."method" IN ('tape_measure', 'laser_measure', 'digital_level', 'inclinometer_app', 'ar_measure_lidar', 'ar_measure', 'visual_estimate', 'venue_declared')),
	CONSTRAINT "measurements_uncertainty_check" CHECK ("measurements"."uncertainty" >= 0),
	CONSTRAINT "measurements_value_non_negative" CHECK ("measurements"."value" >= 0),
	CONSTRAINT "measurements_unit_matches_quantity" CHECK (
		("measurements"."quantity" IN ('clear_width', 'step_height', 'threshold_height', 'turning_diameter', 'ramp_length') AND "measurements"."unit" IN ('cm', 'mm'))
		OR ("measurements"."quantity" = 'slope' AND "measurements"."unit" IN ('percent', 'degrees'))
		OR ("measurements"."quantity" = 'step_count' AND "measurements"."unit" = 'count')
	),
	CONSTRAINT "measurements_note_length" CHECK (length("measurements"."note") <= 500)
);
--> statement-breakpoint
CREATE TABLE "verifications" (
	"id" uuid PRIMARY KEY NOT NULL,
	"observation_id" uuid NOT NULL,
	"verifier_id" uuid NOT NULL,
	"verdict" text NOT NULL,
	"comment" text,
	"evidence_media_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "verifications_verdict_check" CHECK ("verifications"."verdict" IN ('confirm', 'dispute', 'outdated', 'resolved')),
	CONSTRAINT "verifications_comment_length" CHECK (length("verifications"."comment") <= 1000),
	CONSTRAINT "verifications_observation_id_verifier_id_verdict_unique" UNIQUE ("observation_id", "verifier_id", "verdict")
);
--> statement-breakpoint
CREATE TABLE "reviews" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL,
	"author_id" uuid NOT NULL,
	"visit_date" date,
	"answers" jsonb NOT NULL,
	"body" text,
	"language" text,
	"moderation_state" text DEFAULT 'visible' NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "reviews_answers_is_object" CHECK (jsonb_typeof("reviews"."answers") = 'object'),
	CONSTRAINT "reviews_body_length" CHECK (length("reviews"."body") <= 2000),
	CONSTRAINT "reviews_moderation_state_check" CHECK ("reviews"."moderation_state" IN ('visible', 'flagged', 'removed')),
	CONSTRAINT "reviews_place_id_author_id_unique" UNIQUE ("place_id", "author_id")
);
--> statement-breakpoint
ALTER TABLE "measurements" ADD CONSTRAINT "measurements_observation_id_observations_id_fk" FOREIGN KEY ("observation_id") REFERENCES "public"."observations"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "measurements" ADD CONSTRAINT "measurements_measured_by_users_id_fk" FOREIGN KEY ("measured_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "verifications" ADD CONSTRAINT "verifications_observation_id_observations_id_fk" FOREIGN KEY ("observation_id") REFERENCES "public"."observations"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "verifications" ADD CONSTRAINT "verifications_verifier_id_users_id_fk" FOREIGN KEY ("verifier_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "verifications" ADD CONSTRAINT "verifications_evidence_media_id_media_assets_id_fk" FOREIGN KEY ("evidence_media_id") REFERENCES "public"."media_assets"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "reviews" ADD CONSTRAINT "reviews_place_id_places_id_fk" FOREIGN KEY ("place_id") REFERENCES "public"."places"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "reviews" ADD CONSTRAINT "reviews_author_id_users_id_fk" FOREIGN KEY ("author_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "measurements_observation" ON "measurements" USING btree ("observation_id");--> statement-breakpoint
CREATE INDEX "verifications_observation" ON "verifications" USING btree ("observation_id");--> statement-breakpoint
CREATE INDEX "reviews_place_updated" ON "reviews" USING btree ("place_id", "updated_at" DESC) WHERE "reviews"."moderation_state" = 'visible';
