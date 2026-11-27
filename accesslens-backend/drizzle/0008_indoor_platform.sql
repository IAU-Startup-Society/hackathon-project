-- Indoor spatial platform (docs/indoor-platform/04): connection lengths, published graph versions
-- (immutable snapshots) and temporary barrier reports. Hand-written (PARALLEL-WORK §4).
-- Enum lists equal @accesslens/contracts indoor.ts; test/integration/indoor.test.ts compares them.

ALTER TABLE "checkpoint_connections" ADD COLUMN "length_m" real;--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD COLUMN "length_method" text;--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_length_m_check" CHECK ("length_m" IS NULL OR ("length_m" > 0 AND "length_m" <= 5000));--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_length_method_check" CHECK ("length_method" IN ('tape_measure', 'laser_measure', 'measuring_wheel', 'paced_estimate'));--> statement-breakpoint
ALTER TABLE "checkpoint_connections" ADD CONSTRAINT "checkpoint_connections_length_needs_method" CHECK (("length_m" IS NULL) = ("length_method" IS NULL));--> statement-breakpoint

CREATE TABLE "place_graph_versions" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL REFERENCES "places"("id") ON DELETE CASCADE,
	"version" integer NOT NULL,
	"snapshot" jsonb NOT NULL,
	"node_count" integer NOT NULL,
	"edge_count" integer NOT NULL,
	"note" text,
	"restored_from" integer,
	"is_fixture" boolean DEFAULT false NOT NULL,
	"published_by" uuid REFERENCES "users"("id"),
	"published_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "place_graph_versions_place_version_unique" UNIQUE ("place_id", "version"),
	CONSTRAINT "place_graph_versions_version_check" CHECK ("version" >= 1),
	CONSTRAINT "place_graph_versions_counts_check" CHECK ("node_count" >= 0 AND "edge_count" >= 0),
	CONSTRAINT "place_graph_versions_snapshot_is_object" CHECK (jsonb_typeof("snapshot") = 'object'),
	CONSTRAINT "place_graph_versions_note_check" CHECK ("note" IS NULL OR length("note") BETWEEN 1 AND 500)
);--> statement-breakpoint

CREATE TABLE "barrier_reports" (
	"id" uuid PRIMARY KEY NOT NULL,
	"place_id" uuid NOT NULL REFERENCES "places"("id") ON DELETE CASCADE,
	"checkpoint_id" uuid REFERENCES "checkpoints"("id") ON DELETE CASCADE,
	"connection_id" uuid REFERENCES "checkpoint_connections"("id") ON DELETE CASCADE,
	"category" text NOT NULL,
	"note" text,
	"state" text DEFAULT 'reported' NOT NULL,
	"is_test" boolean DEFAULT false NOT NULL,
	"corroborations" integer DEFAULT 0 NOT NULL,
	"reported_by" uuid NOT NULL REFERENCES "users"("id"),
	"reviewed_by" uuid REFERENCES "users"("id"),
	"confirmed_at" timestamp with time zone,
	"resolved_at" timestamp with time zone,
	"recheck_after" timestamp with time zone NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "barrier_reports_category_check" CHECK ("category" IN ('elevator_out_of_service', 'blocked_path', 'closed_entrance', 'closed_door', 'temporary_obstruction', 'construction', 'surface_hazard', 'other')),
	CONSTRAINT "barrier_reports_state_check" CHECK ("state" IN ('reported', 'confirmed', 'resolved', 'rejected')),
	CONSTRAINT "barrier_reports_one_target" CHECK (("checkpoint_id" IS NULL) <> ("connection_id" IS NULL)),
	CONSTRAINT "barrier_reports_note_check" CHECK ("note" IS NULL OR length("note") BETWEEN 1 AND 280),
	CONSTRAINT "barrier_reports_confirmed_needs_time" CHECK ("state" <> 'confirmed' OR "confirmed_at" IS NOT NULL),
	CONSTRAINT "barrier_reports_resolved_needs_time" CHECK ("state" <> 'resolved' OR "resolved_at" IS NOT NULL),
	CONSTRAINT "barrier_reports_corroborations_check" CHECK ("corroborations" >= 0)
);--> statement-breakpoint
CREATE INDEX "barrier_reports_place_open" ON "barrier_reports" ("place_id") WHERE "state" IN ('reported', 'confirmed');--> statement-breakpoint
CREATE INDEX "barrier_reports_place_updated" ON "barrier_reports" ("place_id", "updated_at");--> statement-breakpoint
CREATE INDEX "observations_connection" ON "observations" ("connection_id") WHERE "connection_id" IS NOT NULL;
